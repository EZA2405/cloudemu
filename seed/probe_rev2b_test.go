package seed_test

import (
	"crypto/rand"
	"crypto/rsa"
	"crypto/x509"
	"encoding/pem"
	"testing"

	"github.com/stretchr/testify/require"

	"github.com/stackshy/cloudemu/v2"
	"github.com/stackshy/cloudemu/v2/seed"
)

func TestProbeSeedKeyAddedLater(t *testing.T) {
	const id = "ocid1.user.oc1..aaaaaaaaseeded"
	mk := func() string {
		key, err := rsa.GenerateKey(rand.Reader, 2048)
		require.NoError(t, err)
		der, err := x509.MarshalPKIXPublicKey(&key.PublicKey)
		require.NoError(t, err)
		return string(pem.EncodeToMemory(&pem.Block{Type: "PUBLIC KEY", Bytes: der}))
	}
	p := cloudemu.NewOCI()
	tgt := seed.Target{OCIUsers: p.Identity.Mock}
	k1, k2 := mk(), mk()
	require.NoError(t, seed.Apply(t.Context(), seed.Fixtures{OCIUsers: []seed.OCIUser{{ID: id, Name: "a", APIKeys: []string{k1}}}}, tgt))
	require.NoError(t, seed.Apply(t.Context(), seed.Fixtures{OCIUsers: []seed.OCIUser{{ID: id, Name: "a", APIKeys: []string{k1, k2}}}}, tgt, seed.IgnoreExisting()))
	keys, err := p.Identity.ListAPIKeys(t.Context(), id)
	require.NoError(t, err)
	if len(keys) != 2 {
		t.Errorf("SEEDKEY %d keys, want 2", len(keys))
	}
}
