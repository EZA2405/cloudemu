package firestore_test

import (
	"encoding/json"
	"net/url"
	"strings"
	"testing"
)

func TestRevOrderedPages(t *testing.T) {
	gp := func(a, b string) string { return `{"geoPointValue":{"latitude":` + a + `,"longitude":` + b + `}}` }
	arr := func(v string) string { return `{"arrayValue":{"values":[` + v + `]}}` }
	mp := func(v string) string { return `{"mapValue":{"fields":{"x":` + v + `}}}` }
	ti := func(s string) string { return `{"timestampValue":"` + s + `"}` }
	for name, vals := range map[string][]string{
		"int":    {`{"integerValue":"3"}`, `{"integerValue":"1"}`, `{"integerValue":"2"}`},
		"nan":    {`{"doubleValue":3}`, `{"doubleValue":"NaN"}`, `{"doubleValue":1}`},
		"inf":    {`{"doubleValue":"Infinity"}`, `{"doubleValue":"-Infinity"}`, `{"doubleValue":1}`},
		"null":   {`{"nullValue":null}`, `{"integerValue":"1"}`, `{"nullValue":null}`},
		"time":   {ti("2026-01-01T00:00:00Z"), ti("2026-01-01T00:00:00.5Z"), ti("2026-01-01T05:30:00.25+05:30")},
		"geo":    {gp("1.5", "2"), gp("3", "4"), gp("0", "0")},
		"arrgeo": {arr(gp("1.5", "2")), arr(gp("3", "4")), arr(gp("0", "0")), arr(gp("7", "0")), arr(gp("8", "0"))},
		"mapgeo": {mp(gp("1.5", "2")), mp(gp("3", "4")), mp(gp("0", "0")), mp(gp("7", "0")), mp(gp("8", "0"))},
		"maptime": {mp(ti("2026-01-01T00:00:00Z")), mp(ti("2026-01-01T00:00:01Z")), mp(ti("2025-01-01T00:00:01Z"))},
		"bytes":  {`{"bytesValue":"/w=="}`, `{"bytesValue":"AA=="}`, `{"bytesValue":"AQ=="}`},
		"mixed":  {`{"stringValue":"é<&>"}`, `{"booleanValue":true}`, `{"nullValue":null}`, `{"integerValue":"9007199254740993"}`, `{"integerValue":"9007199254740992"}`},
	} {
		for _, dir := range []string{"", " desc"} {
			t.Run(name+dir, func(t *testing.T) {
				ts := newParityServer(t)
				base := "/v1/projects/par/databases/(default)/documents/c"
				for i, v := range vals {
					id := string(rune('a' + i))
					if c, b := rest(t, ts, "PATCH", base+"/"+id, `{"fields":{"v":`+v+`}}`); c != 200 {
						t.Fatal(c, b)
					}
				}
				walk := func(size string) string {
					var ids []string
					tok := ""
					for range 12 {
						c, b := rest(t, ts, "GET", base+"?pageSize="+size+"&orderBy="+url.QueryEscape("v"+dir)+"&pageToken="+url.QueryEscape(tok), "")
						if c != 200 {
							t.Fatal(c, b)
						}
						var o struct {
							Documents     []struct{ Name string }
							NextPageToken string
						}
						if err := json.Unmarshal([]byte(b), &o); err != nil {
							t.Fatal(err)
						}
						for _, d := range o.Documents {
							ids = append(ids, d.Name[strings.LastIndex(d.Name, "/")+1:])
						}
						if tok = o.NextPageToken; tok == "" {
							return strings.Join(ids, " ")
						}
					}
					return "ENDLESS " + strings.Join(ids, " ")
				}
				if full, paged := walk("50"), walk("1"); full != paged {
					t.Errorf("full %q paged %q", full, paged)
				}
			})
		}
	}
}
