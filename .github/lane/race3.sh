set +e +o pipefail
df -h / | tail -1; sudo -n rm -rf /usr/local/lib/android /usr/share/dotnet /opt/ghc /usr/local/.ghcup; df -h / | tail -1
python3 - <<'P' > /tmp/race-step.sh
import re
s=open('.github/workflows/ci.yml').read()
i=s.index('      - name: race (changed packages'); b=s[s.index('        run: |\n',i)+15:s.index('      - name: disk space left',i)]
b='\n'.join(l[10:] for l in b.split('\n'))
b=b.replace('${{ github.event_name }}','workflow_dispatch').replace('${{ strategy.job-index }}','3').replace('${{ strategy.job-total }}','4')
print(b)
P
( while sleep 120; do echo "DISK $(df -h / | tail -1) cache $(du -sh $(go env GOCACHE) | cut -f1)"; done ) & W=$!
CLOUDEMU_SERVE=guards bash /tmp/race-step.sh; rc=$?; kill $W; df -h / | tail -1; echo "race exit $rc"; exit $rc
