package main

import (
	"archive/zip"
	"bytes"
	"crypto/sha256"
	"fmt"
	"os"
	"testing"
)

func TestInstall(t *testing.T) {
	root := t.TempDir()
	var b bytes.Buffer
	z := zip.NewWriter(&b)
	f, _ := z.Create("native/libTest.so")
	f.Write([]byte("ok"))
	z.Close()
	ps := []pkg{{"test", "1", []library{{"native/libTest.so", fmt.Sprintf("%x", sha256.Sum256([]byte("ok")))}}}}
	get := func(pkg) ([]byte, error) { return b.Bytes(), nil }
	if err := install(root, ps, get); err != nil {
		t.Fatal(err)
	}
	prev, _ := os.Readlink(root + "/current")
	offline := func(pkg) ([]byte, error) { t.Fatal("unexpected download"); return nil, nil }
	if err := install(root, ps, offline); err != nil {
		t.Fatal(err)
	}
	ps[0].libs[0].hash = "bad"
	if install(root, ps, get) == nil {
		t.Fatal("accepted bad digest")
	}
	if link, _ := os.Readlink(root + "/current"); link != prev || link == "" {
		t.Fatal("lost old set")
	}
	ps[0].libs[0].path = "missing"
	if install(root, ps, get) == nil {
		t.Fatal("accepted missing library")
	}
}
func TestLive(t *testing.T) {
	if os.Getenv("GPU_PV_LIVE") != "1" {
		t.Skip()
	}
	root := t.TempDir()
	if err := install(root, packages, fetch); err != nil {
		t.Fatal(err)
	}
	if err := install(root, packages, func(pkg) ([]byte, error) { t.Fatal("cache miss"); return nil, nil }); err != nil {
		t.Fatal(err)
	}
}
