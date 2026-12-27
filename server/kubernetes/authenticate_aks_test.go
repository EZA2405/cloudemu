package kubernetes_test

import (
	"net/http"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	apierrors "k8s.io/apimachinery/pkg/api/errors"

	k8s "github.com/stackshy/cloudemu/v2/providers/kubernetes"
	kubeserver "github.com/stackshy/cloudemu/v2/server/kubernetes"
)

// TestAKSSignIn: Entra tokens open only a cluster with the integration, and the
// kubeconfig token only one with local accounts.
func TestAKSSignIn(t *testing.T) {
	const entraToken = "entra-token"

	api := k8s.NewAPIServer()
	verifiers := &kubeserver.Verifiers{}
	verifiers.Register(k8s.DistributionAKS, func(_ *http.Request, _ k8s.ClusterCredentials, token string) bool {
		return token == entraToken
	})

	for name, c := range map[string]struct {
		signIn        k8s.SignIn
		verifiers     *kubeserver.Verifiers
		entra, static bool
	}{
		"local accounts only":  {k8s.SignIn{}, verifiers, false, true},
		"Entra and local":      {k8s.SignIn{Entra: true}, verifiers, true, true},
		"Entra only":           {k8s.SignIn{Entra: true, NoLocalAccounts: true}, verifiers, true, false},
		"Entra, no Azure here": {k8s.SignIn{Entra: true}, nil, false, true},
	} {
		t.Run(name, func(t *testing.T) {
			base := gated(t, api, c.verifiers)
			uid, _ := api.RegisterCluster()
			require.True(t, api.SetClusterOwner(uid, k8s.DistributionAKS, name))
			require.True(t, api.SetClusterSignIn(uid, c.signIn))

			for token, accepted := range map[string]bool{entraToken: c.entra, api.ClusterToken(uid): c.static, adminToken: true, "x": false} {
				err := listNamespaces(t.Context(), clientset(t, base, uid, token))
				if accepted {
					assert.NoError(t, err)
				} else {
					assert.True(t, apierrors.IsUnauthorized(err), "%v", err)
				}
			}
		})
	}

	assert.False(t, api.SetClusterSignIn("gone", k8s.SignIn{}))
}
