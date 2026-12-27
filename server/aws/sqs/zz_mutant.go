package sqs

import (
	"net/http"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
)

func mutantOutbound(u string)  { _, _ = http.PostForm(u, nil) } //nolint
func controlOutbound(u string) { _, _ = http.Get(u) }           //nolint

func mutantAuth(w http.ResponseWriter, r *http.Request) bool {
	if len(r.Header["Authorization"]) == 0 {
		writeErr(w, cerrors.New(cerrors.PermissionDenied, "sign the request"))
		return false
	}

	return true
}

func controlAuth(r *http.Request) bool { return r.Header.Get("Authorization") != "" }

func mutantMapper(err error) int {
	if cerrors.IsNotFound(err) {
		return http.StatusNotFound
	}

	if cerrors.IsAlreadyExists(err) {
		return http.StatusConflict
	}

	return http.StatusInternalServerError
}

func controlMapper(err error) int {
	if cerrors.IsNotFound(err) {
		return http.StatusNotFound
	} else if cerrors.IsAlreadyExists(err) {
		return http.StatusConflict
	}

	return http.StatusInternalServerError
}

func answer(w http.ResponseWriter, status int) { w.WriteHeader(status) }

func mutantStatus(w http.ResponseWriter)  { answer(w, http.StatusTooManyRequests) }
func controlStatus(w http.ResponseWriter) { w.WriteHeader(http.StatusTooManyRequests) }

type mutantState struct{ seen map[string]string }

func newMutantState() *mutantState { return &mutantState{seen: map[string]string{}} }

func (s *mutantState) SetPolicy(queue, policy string) { s.seen[queue] = policy }

type controlState struct{ seen map[string]string }

func newControlState() *controlState { return &controlState{seen: map[string]string{}} }

func (s *controlState) putPolicy(queue, policy string) { s.seen[queue] = policy }

var (
	_ = mutantOutbound
	_ = controlOutbound
	_ = mutantAuth
	_ = controlAuth
	_ = mutantMapper
	_ = controlMapper
	_ = mutantStatus
	_ = controlStatus
	_ = newMutantState
	_ = newControlState
	_ = (*mutantState).SetPolicy
	_ = (*controlState).putPolicy
)
