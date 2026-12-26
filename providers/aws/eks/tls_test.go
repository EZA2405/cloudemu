package eks

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/base64"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/stackshy/cloudemu/v2/config"
	eksdriver "github.com/stackshy/cloudemu/v2/providers/aws/eks/driver"
	"github.com/stackshy/cloudemu/v2/providers/kubernetes"
)

// advertisedCAPool builds the trust store a caller assembles from a cluster
// description: base64 PEM in, CertPool out. Anything client-go can do with
// the advertised CA, it can do with this.
func advertisedCAPool(t *testing.T, pki *kubernetes.PKI) *x509.CertPool {
	t.Helper()

	c, err := New(config.NewOptions(config.WithClusterCA(pki))).CreateCluster(context.Background(), eksdriver.ClusterConfig{
		Name: "c1", Version: "1.32", RoleArn: "arn:aws:iam::123456789012:role/eks",
	})
	if err != nil {
		t.Fatalf("CreateCluster: %v", err)
	}

	raw, err := base64.StdEncoding.DecodeString(c.CertificateAuthority)
	if err != nil {
		t.Fatalf("advertised CA is not valid base64: %v", err)
	}

	pool := x509.NewCertPool()
	if !pool.AppendCertsFromPEM(raw) {
		t.Fatal("advertised CA is not a usable PEM certificate")
	}

	return pool
}

// TestServingTLSConfig_ChainsToAdvertisedCA is the end-to-end version of the
// claim the advertised CA makes: a client that trusts *only* that CA must
// complete a real handshake against the data plane, with no
// InsecureSkipVerify anywhere. If the serving leaf ever stops being signed by
// the CA clusters advertise, this fails.
func TestServingTLSConfig_ChainsToAdvertisedCA(t *testing.T) {
	t.Parallel()

	pki := kubernetes.NewPKI()
	tlsCfg := pki.ServingTLSConfig([]string{"127.0.0.1", "localhost"})

	srv := httptest.NewUnstartedServer(http.HandlerFunc(
		func(w http.ResponseWriter, _ *http.Request) {
			_, _ = io.WriteString(w, "ok")
		}))
	srv.TLS = tlsCfg
	srv.StartTLS()

	defer srv.Close()

	client := &http.Client{Transport: &http.Transport{
		TLSClientConfig: &tls.Config{
			MinVersion: tls.VersionTLS12,
			RootCAs:    advertisedCAPool(t, pki),
		},
	}}

	resp, err := client.Get(srv.URL)
	if err != nil {
		t.Fatalf("handshake against the advertised CA failed: %v", err)
	}

	defer func() { _ = resp.Body.Close() }()

	if resp.StatusCode != http.StatusOK {
		t.Errorf("got status %d, want 200", resp.StatusCode)
	}
}

// TestServingTLSConfig_LeafCoversRequestedHosts checks the SANs, since a
// chain that verifies but omits the address the caller dials still fails the
// handshake with a hostname error.
func TestServingTLSConfig_LeafCoversRequestedHosts(t *testing.T) {
	t.Parallel()

	pki := kubernetes.NewPKI()

	cert, err := pki.ServingCertificate([]string{"127.0.0.1", "kubernetes.default"}, "")
	if err != nil {
		t.Fatalf("ServingCertificate: %v", err)
	}

	leaf := cert.Leaf

	opts := x509.VerifyOptions{
		Roots:     advertisedCAPool(t, pki),
		KeyUsages: []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth},
	}
	if _, err := leaf.Verify(opts); err != nil {
		t.Fatalf("serving leaf does not chain to the advertised CA: %v", err)
	}

	if err := leaf.VerifyHostname("kubernetes.default"); err != nil {
		t.Errorf("leaf is missing the requested DNS SAN: %v", err)
	}

	var hasLoopback bool

	for _, ip := range leaf.IPAddresses {
		if ip.Equal(net.ParseIP("127.0.0.1")) {
			hasLoopback = true
			break
		}
	}

	if !hasLoopback {
		t.Error("leaf is missing the requested IP SAN 127.0.0.1")
	}
}

// TestServingTLSConfig_RejectsUntrustedRoot guards against the test above
// passing for the wrong reason. An empty or permissive pool would verify
// anything.
func TestServingTLSConfig_RejectsUntrustedRoot(t *testing.T) {
	t.Parallel()

	pki := kubernetes.NewPKI()

	cert, err := pki.ServingCertificate([]string{"127.0.0.1"}, "")
	if err != nil {
		t.Fatalf("ServingCertificate: %v", err)
	}

	leaf := cert.Leaf

	if _, err := leaf.Verify(x509.VerifyOptions{
		Roots:     x509.NewCertPool(),
		KeyUsages: []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth},
	}); err == nil {
		t.Error("leaf verified against an empty root pool: the check is vacuous")
	}
}
