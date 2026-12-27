package cosmosaccount

import (
	"net/http"
	"strings"

	"github.com/stackshy/cloudemu/v2/server/wire/azurearm"
)

// checkedName returns the {name} of /providers/Microsoft.DocumentDB/
// databaseAccountNames/{name}. The path has no subscription: account names are
// unique over all of Azure.
func checkedName(urlPath string) (string, bool) {
	rest, ok := strings.CutPrefix(strings.ToLower(urlPath), strings.ToLower("/providers/"+providerName+"/"+typeNames+"/"))

	return rest, ok && rest != "" && !strings.Contains(rest, "/")
}

// checkNameExists answers DatabaseAccountsClient.CheckNameExists: 200 when the
// name is taken, 404 when it is free, no body either way.
func (h *Handler) checkNameExists(w http.ResponseWriter, r *http.Request, name string) {
	if r.Method != http.MethodHead {
		azurearm.WriteError(w, http.StatusMethodNotAllowed, "MethodNotAllowed", "method not allowed")
		return
	}

	if h.attrs == nil {
		w.WriteHeader(http.StatusNotFound)
		return
	}

	exists, err := h.attrs.AccountNameExists(r.Context(), name)
	if err != nil {
		azurearm.WriteCErr(w, err)
		return
	}

	if !exists {
		w.WriteHeader(http.StatusNotFound)
		return
	}

	w.WriteHeader(http.StatusOK)
}
