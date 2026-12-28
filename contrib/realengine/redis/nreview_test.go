package redis

import (
	"context"
	"net"
	"testing"

	"github.com/stackshy/cloudemu/v2/config"
)

func TestNReviewPortTakenOnLoopback(t *testing.T) {
	l, err := net.Listen("tcp", "127.0.0.1:6379")
	if err != nil {
		t.Skip(err)
	}
	defer l.Close()

	e := NewOn("0.0.0.0")
	defer e.Close()

	res, err := e.Provision(context.Background(), config.CacheProvisionRequest{CacheID: "c", Engine: "redis"})
	t.Logf("a program holds 127.0.0.1:6379; the cache got %v %v", res, err)

	if res.Port == 6379 {
		t.Fatal("clients of the cache reach the other program")
	}
}
