base64 -d > server/serverkit/zz_genmiss.go <<'B'
cGFja2FnZSBzZXJ2ZXJraXQKCmltcG9ydCAoCgkiY29udGV4dCIKCSJjcnlwdG8vc2hhMjU2IgoJImZtdCIKCSJvcyIKCSJzeW5j
L2F0b21pYyIKCSJ0aW1lIgoKCSJnaXRodWIuY29tL3N0YWNrc2h5L2Nsb3VkZW11L3YyL2ludGVybmFsL3NuYXBzaG90IgopCgp2
YXIgZ2F0ZURpcnR5IGF0b21pYy5VaW50NjQKCnR5cGUgZ2F0ZVNlZW4gc3RydWN0IHsKCXN2YyAgIHNuYXBzaG90LlNuYXBzaG90
dGFibGUKCWdlbiAgIHVpbnQ2NAoJdmVyICAgYm9vbAoJcmF3ICAgW11ieXRlCglzdW0gICBbMzJdYnl0ZQoJZGlydHkgdWludDY0
Cn0KCmZ1bmMgZ2F0ZURpZmYoYSwgYiBbXWJ5dGUpIHN0cmluZyB7CglpIDo9IDAKCWZvciBpIDwgbGVuKGEpICYmIGkgPCBsZW4o
YikgJiYgYVtpXSA9PSBiW2ldIHsKCQlpKysKCX0KCWZyb20gOj0gbWF4KDAsIGktMTIwKQoJcmV0dXJuIGZtdC5TcHJpbnRmKCIu
Li4lcVxuICAtPi4uLiVxIiwgYVtmcm9tOm1pbihsZW4oYSksIGkrMTYwKV0sIGJbZnJvbTptaW4obGVuKGIpLCBpKzE2MCldKQp9
CgpmdW5jIChhICpBcHApIGdhdGVXYXRjaCgpIHsKCV8gPSBvcy5Na2RpckFsbCgiL3RtcC9nZW5taXNzIiwgMG83NTUpCglmLCBl
cnIgOj0gb3MuT3BlbkZpbGUoZm10LlNwcmludGYoIi90bXAvZ2VubWlzcy8lZC5sb2ciLCBvcy5HZXRwaWQoKSksIG9zLk9fQ1JF
QVRFfG9zLk9fQVBQRU5EfG9zLk9fV1JPTkxZLCAwbzY0NCkKCWlmIGVyciAhPSBuaWwgewoJCXJldHVybgoJfQoJbGFzdCA6PSBt
YXBbc3RyaW5nXWdhdGVTZWVue30KCW4sIGJ1c3kgOj0gMCwgMAoJZm9yIDsgOyB0aW1lLlNsZWVwKDYwICogdGltZS5NaWxsaXNl
Y29uZCkgewoJCWlmIG4rKzsgbiU1MCA9PSAwIHsKCQkJZm10LkZwcmludGYoZiwgIkFMSVZFICVkIGJ1c3kgJWQgc2VydmljZXMg
JWRcbiIsIG4sIGJ1c3ksIGxlbihsYXN0KSkKCQl9CgkJY3R4IDo9IGNvbnRleHQuQmFja2dyb3VuZCgpCgkJcmVzdW1lLCBlcnIg
Oj0gYS5nYXRlLlBhdXNlKGN0eCwgMjAwKnRpbWUuTWlsbGlzZWNvbmQpCgkJaWYgZXJyICE9IG5pbCB7CgkJCWlmIGJ1c3krKzsg
YnVzeSU1ID09IDEgewoJCQkJZm10LkZwcmludGYoZiwgIkJVU1kgJXZcbiIsIGVycikKCQkJfQoJCQljb250aW51ZQoJCX0KCQlh
LnJlYnVpbGRNdS5Mb2NrKCkKCQl0YXJnZXRzLCBlcnIgOj0gYS5wZXJzaXN0VGFyZ2V0cygpCgkJYS5yZWJ1aWxkTXUuVW5sb2Nr
KCkKCQlpZiBlcnIgIT0gbmlsIHsKCQkJcmVzdW1lKCkKCQkJY29udGludWUKCQl9CgkJdHlwZSBvbmUgc3RydWN0IHsKCQkJZnIg
c25hcHNob3QuRnJvemVuCgkJCWdhdGVTZWVuCgkJfQoJCWdvdCA6PSBtYXBbc3RyaW5nXW9uZXt9CgkJZCA6PSBnYXRlRGlydHku
TG9hZCgpCgkJZm9yIHAsIHNzIDo9IHJhbmdlIHRhcmdldHMgewoJCQlmb3IgbmFtZSwgcyA6PSByYW5nZSBzcyB7CgkJCQlpZiBz
ID09IG5pbCB7CgkJCQkJY29udGludWUKCQkJCX0KCQkJCW8gOj0gb25le2dhdGVTZWVuOiBnYXRlU2VlbntzdmM6IHMsIGRpcnR5
OiBkfX0KCQkJCWlmIHYsIG9rIDo9IHMuKHNuYXBzaG90LlZlcnNpb25lZCk7IG9rIHsKCQkJCQlvLmdlbiwgby52ZXIgPSB2Lkdl
bmVyYXRpb24oKSwgdHJ1ZQoJCQkJfQoJCQkJaWYgby5mciwgZXJyID0gcy5TbmFwc2hvdChjdHgsIHNuYXBzaG90Lk9wdGlvbnN7
SW5jbHVkZUJvZGllczogdHJ1ZX0pOyBlcnIgPT0gbmlsIHsKCQkJCQlnb3RbcCsiLyIrbmFtZV0gPSBvCgkJCQl9CgkJCX0KCQl9
CgkJcmVzdW1lKCkKCQlmb3IgaywgbyA6PSByYW5nZSBnb3QgewoJCQlzZWcsIGVyciA6PSBzbmFwc2hvdC5FbmNvZGUoY3R4LCBv
LmZyLCBzbmFwc2hvdC5Cb2R5VGFibGV7fSkKCQkJaWYgZXJyICE9IG5pbCB7CgkJCQlmbXQuRnByaW50ZihmLCAiRU5DT0RFICVz
ICV2XG4iLCBrLCBlcnIpCgkJCQljb250aW51ZQoJCQl9CgkJCWcgOj0gby5nYXRlU2VlbgoJCQlnLnJhdywgZy5zdW0gPSBzZWcu
U3RhdGUsIHNoYTI1Ni5TdW0yNTYoc2VnLlN0YXRlKQoJCQlpZiB3YXMsIG9rIDo9IGxhc3Rba107IG9rICYmIHdhcy5zdmMgPT0g
Zy5zdmMgJiYgd2FzLnN1bSAhPSBnLnN1bSB7CgkJCQlpZiBnLnZlciAmJiB3YXMuZ2VuID09IGcuZ2VuIHsKCQkJCQlmbXQuRnBy
aW50ZihmLCAiR0VOTUlTUyAlcyBnZW4gJWRcbiAgJXNcbiIsIGssIGcuZ2VuLCBnYXRlRGlmZih3YXMucmF3LCBnLnJhdykpCgkJ
CQl9CgkJCQlpZiB3YXMuZGlydHkgPT0gZy5kaXJ0eSB7CgkJCQkJZm10LkZwcmludGYoZiwgIk5PRElSVFkgJXNcbiAgJXNcbiIs
IGssIGdhdGVEaWZmKHdhcy5yYXcsIGcucmF3KSkKCQkJCX0KCQkJfQoJCQlsYXN0W2tdID0gZwoJCX0KCX0KfQo=

B
set -x
git log -1 --format=%h
python3 - <<'P'
p='server/serverkit/serverkit.go'
s=open(p).read()
s=s.replace("func (a *App) markDirty() {\n","func (a *App) markDirty() {\n\tgateDirty.Add(1)\n",1)
s=s.replace("\ta.flusher.Start()\n","\ta.flusher.Start()\n\tgo a.gateWatch()\n",1)
open(p,'w').write(s)
P
go build -o /tmp/cloudemu ./cmd/cloudemu || exit 1
set +e
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 25m -skip 'TestGate|TestServeLoad|Memory' ./cmd/cloudemu > /tmp/t.log 2>&1; tail -5 /tmp/t.log; grep -E '^\s*--- FAIL' /tmp/t.log | head -20
ls /tmp/genmiss | wc -l
echo ===ALIVE; cat /tmp/genmiss/*.log | grep -c ALIVE; cat /tmp/genmiss/*.log | grep ALIVE | awk '{s+=0; if($6>m)m=$6} END{print "max services",m}'
echo ===GENMISS; grep -h '^GENMISS' /tmp/genmiss/*.log | awk '{print $2}' | sort | uniq -c
echo ===NODIRTY; grep -h '^NODIRTY' /tmp/genmiss/*.log | awk '{print $2}' | sort | uniq -c
echo ===BUSY; grep -h '^BUSY' /tmp/genmiss/*.log | sed 's/([^)]*)//g' | sort | uniq -c | sort -rn | head
echo ===SAMPLES; for s in $(grep -h '^GENMISS' /tmp/genmiss/*.log | awk '{print $2}' | sort -u); do grep -h -m1 -A2 "^GENMISS $s " /tmp/genmiss/*.log | head -3 | cut -c1-700; done
for s in $(grep -h '^NODIRTY' /tmp/genmiss/*.log | awk '{print $2}' | sort -u); do grep -h -m1 -A2 "^NODIRTY $s" /tmp/genmiss/*.log | head -3| cut -c1-700; done
