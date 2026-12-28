set +e
cat > /tmp/old.patch <<'EOFP'
diff --git a/contrib/realengine/postgres/postgres.go b/contrib/realengine/postgres/postgres.go
index 4d6eee992..cacbbce89 100644
--- a/contrib/realengine/postgres/postgres.go
+++ b/contrib/realengine/postgres/postgres.go
@@ -17,6 +17,7 @@ import (
 	"net"
 	"net/url"
 	"os"
+	"path/filepath"
 	"strconv"
 	"strings"
 	"sync"
@@ -25,6 +26,7 @@ import (
 	"github.com/lib/pq"
 	"github.com/stackshy/cloudemu/v2/config"
 	"github.com/stackshy/cloudemu/v2/contrib/realengine/internal/rtaddr"
+	cerrors "github.com/stackshy/cloudemu/v2/errors"
 )
 
 const (
@@ -50,6 +52,10 @@ const (
 	localOnlyRole   = "cloudemu_local_only"
 	defaultRole     = "cloudemu"
 	defaultPassword = "cloudemu"
+
+	// statsLibrary only works when the server loads it at the start, as RDS does.
+	statsLibrary     = "pg_stat_statements"
+	preloadLibraries = "shared_preload_libraries"
 )
 
 // Postgres is a config.DatabaseEngine backed by one real embedded Postgres
@@ -87,6 +93,11 @@ func NewOn(host string, port int) *Postgres {
 //
 //nolint:gocritic // req is the by-value DTO defined by the DatabaseEngine contract
 func (p *Postgres) Provision(ctx context.Context, req config.ProvisionRequest) (config.ProvisionResult, error) {
+	if name := strings.ToLower(req.DBName); name == "template0" || name == "template1" {
+		return config.ProvisionResult{}, cerrors.Newf(cerrors.InvalidArgument,
+			"DBName %s cannot be used. It is a reserved word for this engine", req.DBName)
+	}
+
 	p.mu.Lock()
 	defer p.mu.Unlock()
 
@@ -209,11 +220,11 @@ host all +` + localOnlyRole + ` all reject
 host all all all scram-sha-256
 `
 
-// startParameters opens the server to the hosts of p.listen. It returns nil for
-// a loopback server, which runs with the defaults.
+// startParameters opens the server to the hosts of p.listen. A loopback server
+// keeps the default address and rules.
 func (p *Postgres) startParameters() (map[string]string, error) {
 	if p.listen.Loopback() {
-		return nil, nil
+		return map[string]string{preloadLibraries: statsLibrary}, nil
 	}
 
 	f, err := os.CreateTemp("", "cloudemu-pg-hba-*.conf")
@@ -233,7 +244,7 @@ func (p *Postgres) startParameters() (map[string]string, error) {
 		addresses = "127.0.0.1," + p.listen.Endpoint()
 	}
 
-	return map[string]string{"listen_addresses": addresses, "hba_file": p.hbaFile}, nil
+	return map[string]string{"listen_addresses": addresses, "hba_file": p.hbaFile, preloadLibraries: statsLibrary}, nil
 }
 
 func (p *Postgres) removeHBA() error {
@@ -275,7 +286,7 @@ func (p *Postgres) ensureStarted() error {
 		return fmt.Errorf("start embedded postgres: %w", errors.Join(err, p.removeHBA()))
 	}
 
-	if err := p.createLocalOnlyRole(); err != nil {
+	if err := p.prepareServer(); err != nil {
 		return fmt.Errorf("start embedded postgres: %w", errors.Join(err, pg.Stop(), p.removeHBA()))
 	}
 
@@ -285,16 +296,53 @@ func (p *Postgres) ensureStarted() error {
 	return nil
 }
 
-func (p *Postgres) createLocalOnlyRole() error {
+// prepareServer creates localOnlyRole and opens the extensions to the users.
+func (p *Postgres) prepareServer() error {
 	db, err := p.adminConn(adminDB)
 	if err != nil {
 		return err
 	}
 	defer db.Close()
 
-	_, err = db.ExecContext(context.Background(), "CREATE ROLE "+localOnlyRole+" NOLOGIN")
+	if _, err = db.ExecContext(context.Background(), "CREATE ROLE "+localOnlyRole+" NOLOGIN"); err != nil {
+		return err
+	}
 
-	return err
+	var dir string
+	if err = db.QueryRowContext(context.Background(), `SELECT setting FROM pg_config WHERE name = 'SHAREDIR'`).Scan(&dir); err != nil {
+		return err
+	}
+
+	return trustExtensions(filepath.Join(filepath.FromSlash(dir), "extension"))
+}
+
+// trustExtensions marks extensions as trusted: then CREATE EXTENSION by the
+// owner of a database runs as the superuser. Postgres trusts most harmless ones
+// itself. These are the others that work for a user who isn't a superuser and
+// that reach no files and no other hosts, as dblink and postgres_fdw would.
+func trustExtensions(dir string) error {
+	for _, name := range []string{"moddatetime", "pg_prewarm", statsLibrary, "pgrowlocks"} {
+		if err := trustExtension(filepath.Join(dir, name+".control")); err != nil {
+			return err
+		}
+	}
+
+	return nil
+}
+
+func trustExtension(file string) error {
+	f, err := os.OpenFile(file, os.O_APPEND|os.O_WRONLY, 0) // the last setting counts
+	if errors.Is(err, os.ErrNotExist) {
+		return nil
+	}
+
+	if err != nil {
+		return err
+	}
+
+	_, err = f.WriteString("\ntrusted = true\n")
+
+	return errors.Join(err, f.Close())
 }
 
 // adminConn connects to a database as the engine's superuser. An instance's
diff --git a/providers/aws/ec2/ec2.go b/providers/aws/ec2/ec2.go
index cfeb4ef1a..f59eb825d 100644
--- a/providers/aws/ec2/ec2.go
+++ b/providers/aws/ec2/ec2.go
@@ -811,17 +811,19 @@ func (m *Mock) materializeInstanceVolumes(cfg driver.InstanceConfig, instanceID
 			volType = defaultVolumeType
 		}
 
-		m.createAttachedVolume(instanceID, device, volType, size, bdm.AutoDelete, az, now)
+		m.createAttachedVolume(instanceID, device, volType, size, bdm.AutoDelete, az, now, volumeTags(&cfg))
 	}
 
 	if !bootCreated {
-		m.createAttachedVolume(instanceID, defaultRootDeviceName, defaultVolumeType, imageRootDeviceSize, true, az, now)
+		m.createAttachedVolume(instanceID, defaultRootDeviceName, defaultVolumeType, imageRootDeviceSize, true, az, now, volumeTags(&cfg))
 	}
 }
 
 // createAttachedVolume stores a new EBS volume already in-use and attached to
 // instanceID at device, carrying the attachment-scoped DeleteOnTermination flag.
-func (m *Mock) createAttachedVolume(instanceID, device, volType string, size int, deleteOnTermination bool, az, now string) {
+func (m *Mock) createAttachedVolume(
+	instanceID, device, volType string, size int, deleteOnTermination bool, az, now string, tags map[string]string,
+) {
 	id := fmt.Sprintf("vol-%012d", m.volCounter.Add(1))
 
 	iops, throughput := ebsPerformanceDefaults(volType, size, 0, 0)
@@ -838,6 +840,7 @@ func (m *Mock) createAttachedVolume(instanceID, device, volType string, size int
 		DeleteOnTermination: deleteOnTermination,
 		IOPS:                iops,
 		Throughput:          throughput,
+		Tags:                tags,
 	})
 }
 
diff --git a/providers/aws/ec2/template.go b/providers/aws/ec2/template.go
index df151b75c..9e935da18 100644
--- a/providers/aws/ec2/template.go
+++ b/providers/aws/ec2/template.go
@@ -37,6 +37,19 @@ func launchTags(cfg *driver.InstanceConfig) map[string]string {
 	return tags
 }
 
+// volumeTags are the tags for the volumes of a new instance.
+func volumeTags(cfg *driver.InstanceConfig) map[string]string {
+	tags := map[string]string{}
+
+	for _, spec := range cfg.TagSpecifications {
+		if spec.ResourceType == "volume" {
+			maps.Copy(tags, spec.Tags)
+		}
+	}
+
+	return tags
+}
+
 // templateVersionKey is the store key for one launch-template version.
 func templateVersionKey(name string, version int) string {
 	return name + "#" + strconv.Itoa(version)
@@ -287,8 +300,8 @@ func mergeInstanceConfig(base, override driver.InstanceConfig) driver.InstanceCo
 		out.SecurityGroups = override.SecurityGroups
 	}
 
-	if len(override.Tags) > 0 {
-		out.Tags = override.Tags
+	if len(override.Tags) > 0 || len(override.TagSpecifications) > 0 {
+		out.Tags, out.TagSpecifications = override.Tags, override.TagSpecifications
 	}
 
 	if override.DisableAPITermination {
diff --git a/server/aws/ec2/launch_template.go b/server/aws/ec2/launch_template.go
index 708bf8a42..8a743aa95 100644
--- a/server/aws/ec2/launch_template.go
+++ b/server/aws/ec2/launch_template.go
@@ -323,6 +323,8 @@ func (h *Handler) getLaunchTemplateData(w http.ResponseWriter, r *http.Request)
 // parseLaunchTemplateData reads the LaunchTemplateData.* parameter group into an
 // InstanceConfig. prefix is "LaunchTemplateData".
 func parseLaunchTemplateData(form url.Values, prefix string) computedriver.InstanceConfig {
+	specs := awsquery.TagSpecsAt(form, prefix+".TagSpecification")
+
 	return computedriver.InstanceConfig{
 		ImageID:      form.Get(prefix + ".ImageId"),
 		InstanceType: form.Get(prefix + ".InstanceType"),
@@ -334,12 +336,27 @@ func parseLaunchTemplateData(form url.Values, prefix string) computedriver.Insta
 		// DescribeLaunchTemplateVersions can re-encode it consistently.
 		UserData:       decodeUserData(form.Get(prefix + ".UserData")),
 		SecurityGroups: awsquery.ListStrings(form, prefix+".SecurityGroupId"),
-		Tags:           mergeTagSpecs(awsquery.TagSpecsAt(form, prefix+".TagSpecification"), resourceInstance),
+		Tags:           mergeTagSpecs(specs, resourceInstance),
+
+		TagSpecifications: toTagSpecifications(specs),
 
 		DisableAPITermination: form.Get(prefix+".DisableApiTermination") == formTrue,
 	}
 }
 
+// toTagSpecifications keeps the order. One without tags is left out.
+func toTagSpecifications(specs []awsquery.TagSpec) []computedriver.TagSpecification {
+	var out []computedriver.TagSpecification
+
+	for _, s := range specs {
+		if len(s.Tags) > 0 {
+			out = append(out, computedriver.TagSpecification{ResourceType: s.ResourceType, Tags: s.Tags})
+		}
+	}
+
+	return out
+}
+
 func toLaunchTemplateXML(lt *computedriver.LaunchTemplate) launchTemplateXML {
 	return launchTemplateXML{
 		LaunchTemplateID:     lt.ID,
@@ -369,7 +386,12 @@ func toLaunchTemplateVersionXML(v *computedriver.LaunchTemplateVersion) launchTe
 //nolint:gocritic // hugeParam: value copy of a small config for read-only projection.
 func toLaunchTemplateDataXML(cfg computedriver.InstanceConfig) launchTemplateDataXML {
 	var tagSpecs []launchTemplateTagSpecXML
-	if len(cfg.Tags) > 0 {
+	for _, s := range cfg.TagSpecifications {
+		tagSpecs = append(tagSpecs, launchTemplateTagSpecXML{ResourceType: s.ResourceType, Tags: toTagItems(s.Tags)})
+	}
+
+	// A template from the Go API or an older snapshot has only the tags of the instance.
+	if len(tagSpecs) == 0 && len(cfg.Tags) > 0 {
 		tagSpecs = []launchTemplateTagSpecXML{{ResourceType: resourceInstance, Tags: toTagItems(cfg.Tags)}}
 	}
 
diff --git a/server/aws/ec2/operations.go b/server/aws/ec2/operations.go
index 18f84aad1..2773dfb4f 100644
--- a/server/aws/ec2/operations.go
+++ b/server/aws/ec2/operations.go
@@ -66,6 +66,9 @@ const (
 // resourceInstance is the resource type of an instance in tag calls.
 const resourceInstance = "instance"
 
+// resourceVolume is the resource type of a volume in tag calls.
+const resourceVolume = "volume"
+
 // runInstances handles Action=RunInstances.
 func (h *Handler) runInstances(w http.ResponseWriter, r *http.Request) {
 	form := r.Form
@@ -196,9 +199,19 @@ func applyRunInstancesForm(cfg *computedriver.InstanceConfig, form url.Values) {
 		cfg.DisableAPITermination = v == formTrue
 	}
 
-	if tags := mergeTagSpecs(awsquery.TagSpecs(form), resourceInstance); len(tags) > 0 {
+	applyRunTagSpecs(cfg, awsquery.TagSpecs(form))
+}
+
+// applyRunTagSpecs sets the tags of a launch: for each type of resource, the
+// ones of the request replace the ones of the template.
+func applyRunTagSpecs(cfg *computedriver.InstanceConfig, specs []awsquery.TagSpec) {
+	if tags := mergeTagSpecs(specs, resourceInstance); len(tags) > 0 {
 		cfg.Tags = tags
 	}
+
+	if tags := mergeTagSpecs(specs, resourceVolume); len(tags) > 0 {
+		cfg.TagSpecifications = []computedriver.TagSpecification{{ResourceType: resourceVolume, Tags: tags}}
+	}
 }
 
 // parseRunBlockDeviceMappings reads the RunInstances BlockDeviceMapping.N.*
diff --git a/server/aws/ec2/tags.go b/server/aws/ec2/tags.go
index f48c2350b..60c336504 100644
--- a/server/aws/ec2/tags.go
+++ b/server/aws/ec2/tags.go
@@ -143,7 +143,7 @@ func (h *Handler) collectComputeTags(ctx context.Context, recs []tagRecord) []ta
 
 	if vols, err := h.compute.DescribeVolumes(ctx, nil); err == nil {
 		for i := range vols {
-			recs = appendTagRecords(recs, vols[i].ID, "volume", vols[i].Tags)
+			recs = appendTagRecords(recs, vols[i].ID, resourceVolume, vols[i].Tags)
 		}
 	}
 
diff --git a/server/aws/ec2/volume.go b/server/aws/ec2/volume.go
index 4b3ce6f3a..456eb8f46 100644
--- a/server/aws/ec2/volume.go
+++ b/server/aws/ec2/volume.go
@@ -125,7 +125,7 @@ func (h *Handler) createVolume(w http.ResponseWriter, r *http.Request) {
 		Size:             size,
 		VolumeType:       vt,
 		AvailabilityZone: r.Form.Get("AvailabilityZone"),
-		Tags:             mergeTagSpecs(awsquery.TagSpecs(r.Form), "volume"),
+		Tags:             mergeTagSpecs(awsquery.TagSpecs(r.Form), resourceVolume),
 		IOPS:             iops,
 		Throughput:       throughput,
 		Encrypted:        r.Form.Get("Encrypted") == formTrue,
diff --git a/server/wire/sigv4/chunked.go b/server/wire/sigv4/chunked.go
index e7a9139d1..8784f35e8 100644
--- a/server/wire/sigv4/chunked.go
+++ b/server/wire/sigv4/chunked.go
@@ -166,16 +166,41 @@ func (c *chunkReader) nextChunk() error {
 
 // finish reads the trailing headers and checks what is known only at the end.
 func (c *chunkReader) finish() error {
-	var trailers, signature string
+	trailers, signature, err := c.trailers()
+	if err != nil {
+		return err
+	}
+
+	if err := c.signer.checkTrailers(trailers, signature); err != nil {
+		return err
+	}
+
+	if c.want >= 0 && c.read != c.want {
+		return errChunkedLength
+	}
+
+	return io.EOF
+}
+
+// trailers reads the trailing headers and their signature, which either follows
+// them directly or, as AWS documents it, after an empty line.
+func (c *chunkReader) trailers() (trailers, signature string, err error) {
+	apart := false
 
 	for {
 		line, err := c.line()
 		if err != nil {
-			return err
+			return "", "", err
 		}
 
 		if line == "" {
-			break
+			if apart || signature != "" || !c.signer.signsTrailers() {
+				return trailers, signature, nil
+			}
+
+			apart = true
+
+			continue
 		}
 
 		name, value, ok := strings.Cut(line, ":")
@@ -183,23 +208,13 @@ func (c *chunkReader) finish() error {
 
 		switch {
 		case !ok:
-			return errChunkedBody
+			return "", "", errChunkedBody
 		case name == trailerSignature:
 			signature = value
 		default:
 			trailers += name + ":" + value + "\n"
 		}
 	}
-
-	if err := c.signer.checkTrailers(trailers, signature); err != nil {
-		return err
-	}
-
-	if c.want >= 0 && c.read != c.want {
-		return errChunkedLength
-	}
-
-	return io.EOF
 }
 
 // line reads a line without its end. A line longer than the buffer is an error.
@@ -234,8 +249,10 @@ func (s *chunkSigner) checkChunk(signature string) error {
 	return s.check("-PAYLOAD", signature, hex.EncodeToString(empty[:]), sum)
 }
 
+func (s *chunkSigner) signsTrailers() bool { return s != nil && s.trailers }
+
 func (s *chunkSigner) checkTrailers(trailers, signature string) error {
-	if s == nil || !s.trailers {
+	if !s.signsTrailers() {
 		return nil
 	}
 
diff --git a/services/compute/driver/driver.go b/services/compute/driver/driver.go
index 2086374fa..b52d56b2a 100644
--- a/services/compute/driver/driver.go
+++ b/services/compute/driver/driver.go
@@ -52,6 +52,10 @@ type InstanceConfig struct {
 	// values come from (AWS). The instance gets them as aws:ec2launchtemplate tags.
 	LaunchTemplateID      string
 	LaunchTemplateVersion string
+	// TagSpecifications are the tags by resource type, in the order given (AWS).
+	// A launch template shows them all, with the ones of the instance, which
+	// Tags holds too. A launch gives the volumes theirs.
+	TagSpecifications []TagSpecification
 	// Identity is the ARM managed-identity block to attach at launch (Azure
 	// VM identity.type / identity.userAssignedIdentities), when set. Only
 	// Type and UserAssigned (the caller-supplied identity resource IDs) are
@@ -102,6 +106,12 @@ type InstanceConfig struct {
 	ServiceAccountScopes []string
 }
 
+// TagSpecification holds the tags for one type of resource, such as "volume".
+type TagSpecification struct {
+	ResourceType string
+	Tags         map[string]string
+}
+
 // BlockDeviceMapping is one client-supplied block/boot disk request on instance
 // create. It is provider-neutral: AWS maps it from RunInstances
 // BlockDeviceMapping.N, and it is the shared carrier the GCP boot-disk / Azure
diff --git a/services/relationaldb/dbengine/dbengine.go b/services/relationaldb/dbengine/dbengine.go
index 9aa2db221..d18e16879 100644
--- a/services/relationaldb/dbengine/dbengine.go
+++ b/services/relationaldb/dbengine/dbengine.go
@@ -67,6 +67,10 @@ func Provision(ctx context.Context, engine config.DatabaseEngine, inst *rdsdrive
 		Username:   cfg.MasterUsername,
 		Password:   cfg.MasterUserPassword,
 	})
+	if cerrors.IsInvalidArgument(err) {
+		return err
+	}
+
 	if err != nil {
 		return cerrors.Newf(cerrors.Internal, "provision database engine: %v", err)
 	}
EOFP
git apply -R /tmp/old.patch || exit 9
go test ./server/aws/ec2/ -run TestLaunchTemplateTagSpec -count=1 2>&1 | tail -15
go test ./server/wire/sigv4/ -run TestVerifyChunks -count=1 2>&1 | tail -15
cd contrib/realengine; go test ./postgres -count=1 -run 'TestPostgresUserStays|TestRDSPostgresE2E' 2>&1 | tail -30
