set +e
cat > /tmp/old.patch <<'EOFP'
diff --git a/contrib/realengine/postgres/postgres.go b/contrib/realengine/postgres/postgres.go
index 4d6eee992..ae8ad6c8e 100644
--- a/contrib/realengine/postgres/postgres.go
+++ b/contrib/realengine/postgres/postgres.go
@@ -17,14 +17,17 @@ import (
 	"net"
 	"net/url"
 	"os"
+	"path/filepath"
 	"strconv"
 	"strings"
 	"sync"
 
 	embeddedpostgres "github.com/fergusstrange/embedded-postgres"
 	"github.com/lib/pq"
+
 	"github.com/stackshy/cloudemu/v2/config"
 	"github.com/stackshy/cloudemu/v2/contrib/realengine/internal/rtaddr"
+	cerrors "github.com/stackshy/cloudemu/v2/errors"
 )
 
 const (
@@ -50,6 +53,10 @@ const (
 	localOnlyRole   = "cloudemu_local_only"
 	defaultRole     = "cloudemu"
 	defaultPassword = "cloudemu"
+
+	// statsLibrary only works when the server loads it at the start, as RDS does.
+	statsLibrary     = "pg_stat_statements"
+	preloadLibraries = "shared_preload_libraries"
 )
 
 // Postgres is a config.DatabaseEngine backed by one real embedded Postgres
@@ -87,6 +94,11 @@ func NewOn(host string, port int) *Postgres {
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
 
@@ -209,11 +221,11 @@ host all +` + localOnlyRole + ` all reject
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
@@ -233,7 +245,7 @@ func (p *Postgres) startParameters() (map[string]string, error) {
 		addresses = "127.0.0.1," + p.listen.Endpoint()
 	}
 
-	return map[string]string{"listen_addresses": addresses, "hba_file": p.hbaFile}, nil
+	return map[string]string{"listen_addresses": addresses, "hba_file": p.hbaFile, preloadLibraries: statsLibrary}, nil
 }
 
 func (p *Postgres) removeHBA() error {
@@ -275,7 +287,7 @@ func (p *Postgres) ensureStarted() error {
 		return fmt.Errorf("start embedded postgres: %w", errors.Join(err, p.removeHBA()))
 	}
 
-	if err := p.createLocalOnlyRole(); err != nil {
+	if err := p.prepareServer(); err != nil {
 		return fmt.Errorf("start embedded postgres: %w", errors.Join(err, pg.Stop(), p.removeHBA()))
 	}
 
@@ -285,16 +297,53 @@ func (p *Postgres) ensureStarted() error {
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
+	if err := db.QueryRowContext(context.Background(), `SELECT setting FROM pg_config WHERE name = 'SHAREDIR'`).Scan(&dir); err != nil {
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
EOFP
git apply -R /tmp/old.patch || exit 9
cd contrib/realengine; go test ./postgres -count=1 -run 'TestPostgresUserStays' 2>&1 | grep access_test.go
