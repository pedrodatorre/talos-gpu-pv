// SPDX-License-Identifier: GPL-2.0-only
package main

import (
	"archive/zip"
	"bytes"
	"crypto/sha256"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"
)

const feed = "https://pkgs.dev.azure.com/shine-oss/13eb32df-d33f-470f-b930-499535a958b4/_packaging/7925a3a1-b93c-4977-8a97-5b877bf2068b/nuget/v3/flat2"
const limit = 64 << 20

type library struct{ path, hash string }
type pkg struct {
	id, version string
	libs        []library
}

var packages = []pkg{
	{"microsoft.direct3d.linux", "1.611.1-81528511", []library{
		{"build/native/lib/x64/libd3d12.so", "b3d78d409a4dbbe8612551fc0c0d746d3e58d7997ee7eba78ce1064d77cfa8c3"},
		{"build/native/lib/x64/libd3d12core.so", "a4104a2022932d8e6c714f103ebd89db1c5bdbf36fe92151c88d3d93d4e3894d"}}},
	{"microsoft.dxcore.linux.amd64fre", "10.0.26100.1-240331-1435.ge-release", []library{
		{"build/native/lib/libDXCore.so", "83d1671a839bcf71709349e77cd68341515df2e63080765618876996a0f4190c"}}},
}

func (l library) name() string { return strings.ToLower(filepath.Base(l.path)) }
func matches(r io.Reader, hash string) bool {
	h := sha256.New()
	n, err := io.Copy(h, io.LimitReader(r, limit+1))
	return err == nil && n <= limit && fmt.Sprintf("%x", h.Sum(nil)) == hash
}
func cached(path string, l library) bool {
	f, err := os.Open(filepath.Join(path, l.name()))
	if err != nil {
		return false
	}
	defer f.Close()
	return matches(f, l.hash)
}
func fetch(p pkg) ([]byte, error) {
	url := fmt.Sprintf("%s/%s/%s/%s.%s.nupkg", feed, p.id, p.version, p.id, p.version)
	client := http.Client{Timeout: 2 * time.Minute, CheckRedirect: func(req *http.Request, via []*http.Request) error {
		if req.URL.Scheme != "https" || len(via) > 8 {
			return fmt.Errorf("invalid redirect")
		}
		return nil
	}}
	resp, err := client.Get(url)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return nil, fmt.Errorf("HTTP %d", resp.StatusCode)
	}
	return io.ReadAll(io.LimitReader(resp.Body, limit+1))
}
func unpack(dir string, p pkg, b []byte) error {
	if len(b) > limit {
		return fmt.Errorf("package too large")
	}
	z, err := zip.NewReader(bytes.NewReader(b), int64(len(b)))
	if err != nil {
		return err
	}
	for _, l := range p.libs {
		r, err := z.Open(l.path)
		if err != nil {
			return err
		}
		f, err := os.OpenFile(filepath.Join(dir, l.name()), os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0644)
		if err != nil {
			r.Close()
			return err
		}
		ok := matches(io.TeeReader(r, f), l.hash)
		r.Close()
		err = f.Sync()
		closeErr := f.Close()
		if !ok || err != nil || closeErr != nil {
			return fmt.Errorf("write or SHA-256 check failed for %s", l.name())
		}
	}
	return nil
}
func install(root string, pkgs []pkg, get func(pkg) ([]byte, error)) error {
	if err := os.MkdirAll(root, 0755); err != nil {
		return err
	}
	if err := os.Chmod(root, 0755); err != nil {
		return err
	}
	current := filepath.Join(root, "current")
	valid := true
	for _, p := range pkgs {
		for _, l := range p.libs {
			if !cached(current, l) {
				valid = false
			}
		}
	}
	if valid {
		log.Print("verified cached libraries")
		return nil
	}
	dir, err := os.MkdirTemp(root, "set-")
	if err != nil {
		return err
	}
	published := false
	defer func() {
		if !published {
			os.RemoveAll(dir)
		}
	}()
	for _, p := range pkgs {
		b, err := get(p)
		if err != nil {
			return fmt.Errorf("%s: %w", p.id, err)
		}
		if err = unpack(dir, p, b); err != nil {
			return err
		}
	}
	if err = os.Chmod(dir, 0755); err != nil {
		return err
	}
	link := dir + ".link"
	if err = os.Symlink(filepath.Base(dir), link); err != nil {
		return err
	}
	defer os.Remove(link)
	if err = os.Rename(link, current); err != nil {
		return err
	}
	published = true
	log.Print("installed verified Microsoft libraries")
	return nil
}
func main() {
	if err := install("/data", packages, fetch); err != nil {
		log.Fatal(err)
	}
}
