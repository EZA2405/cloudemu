package azure

import (
	"net/http"

	k8s "github.com/stackshy/cloudemu/v2/providers/kubernetes"
	kubeserver "github.com/stackshy/cloudemu/v2/server/kubernetes"
	iamdriver "github.com/stackshy/cloudemu/v2/services/iam/driver"
)

// aksTokenVerifier is the Azure adapter of the Kubernetes authenticate stage:
// an AKS cluster with Microsoft Entra integration takes the access tokens
// kubelogin gets for the AKS server application.
func aksTokenVerifier(tokens iamdriver.AzureTokens) kubeserver.Verifier {
	return func(_ *http.Request, _ k8s.ClusterCredentials, token string) bool {
		_, err := tokens.VerifyTokenFor(token, k8s.AKSServerAppID)

		return err == nil
	}
}
