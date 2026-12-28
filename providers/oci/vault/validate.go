package vault

import (
	"context"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/internal/ocierr"
	"github.com/stackshy/cloudemu/v2/services/secrets/driver"
)

// contentTypeBase64 is the only type a secret's content has.
const contentTypeBase64 = "BASE64"

func required(field string) error { return ocierr.Required(field, "") }

// checkSupported refuses a request that names a field CloudEmu does not model.
// Dropping the field would leave the caller believing it had been applied.
func checkSupported(unsupported []string) error {
	switch {
	case len(unsupported) == 0:
		return nil
	case unsupported[0] == "definedTags":
		return cerrors.New(cerrors.InvalidArgument,
			"definedTags is not emulated: CloudEmu models no tag namespaces, use freeformTags")
	}

	return cerrors.New(cerrors.InvalidArgument, unsupported[0]+" is not emulated")
}

func checkContentType(contentType string) error {
	if contentType == "" || contentType == contentTypeBase64 {
		return nil
	}

	return cerrors.New(cerrors.InvalidArgument,
		"secretContent.contentType "+contentType+" is not supported; only "+contentTypeBase64+" is")
}

// checkCryptoKey checks that a crypto call names a key, and one the endpoint it
// came in on serves. An unknown key is left for the operation to report.
func (m *Mock) checkCryptoKey(keyID, endpointLabel string) error {
	if keyID == "" {
		return required("keyId")
	}

	if endpointLabel == "" {
		return nil
	}

	keyVault, found := m.KeyVaultID(context.Background(), keyID)
	if !found {
		return nil
	}

	if vaultID, ok := m.VaultIDByLabel(context.Background(), endpointLabel); !ok || vaultID != keyVault {
		return cerrors.Newf(cerrors.NotFound, "key %s not found in the vault this endpoint serves", keyID)
	}

	return nil
}

// checkSignInput checks the fields Sign and Verify share.
func (m *Mock) checkSignInput(in *driver.OCISignInput) error {
	if err := m.checkCryptoKey(in.KeyID, in.EndpointLabel); err != nil {
		return err
	}

	if err := ocierr.Required("signingAlgorithm", in.Algorithm); err != nil {
		return err
	}

	if in.Message == nil {
		return required("message")
	}

	return nil
}
