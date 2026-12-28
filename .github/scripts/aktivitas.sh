#!/usr/bin/env bash
# Mengisi README.md di antara penanda AKTIVITAS dengan pembaruan repo publik.
set -euo pipefail
user="$1"
isi="$(mktemp)"
# Repo yang tidak ditampilkan di profil
export SEMBUNYI="kanban-template sample-report-imcell streakly"
kecuali="$(printf " -repo:$user/%s" $SEMBUNYI)"

for tanda in MULAI SELESAI; do
  [ "$(grep -c "^<!-- AKTIVITAS:$tanda -->" README.md)" = 1 ] || { echo "Penanda AKTIVITAS:$tanda tidak ditemukan" >&2; exit 1; }
done

gh api graphql -f user="$user" -f cari="author:$user is:pr is:public sort:created-desc$kecuali" -f query='
query($user: String!, $cari: String!) {
  user(login: $user) {
    repositories(first: 20, privacy: PUBLIC, isFork: false, ownerAffiliations: OWNER, orderBy: {field: PUSHED_AT, direction: DESC}) {
      nodes { name url defaultBranchRef { target { ... on Commit { history(first: 20) { nodes { messageHeadline committedDate url } } } } } }
    }
  }
  search(query: $cari, type: ISSUE, first: 5) {
    nodes { ... on PullRequest { title url state repository { name url } } }
  }
}' --jq '
def aman: gsub("[\\[\\]|<>`*_\\\\]"; " ") | gsub(" +"; " ");
def status: {MERGED: "digabung", OPEN: "terbuka", CLOSED: "ditutup"}[.];
"### Repo yang baru diperbarui", "",
"| Tanggal | Repo | Perubahan terakhir |", "|---|---|---|",
([.data.user.repositories.nodes[]
  | select(.name != $ENV.PROFIL and (.name | IN($ENV.SEMBUNYI | split(" ")[]) | not) and .defaultBranchRef != null)
  | . as $r
  | (first(.defaultBranchRef.target.history.nodes[] | select(.messageHeadline | startswith("Merge ") | not)))
  | {tgl: .committedDate, baris: "| \(.committedDate[:10]) | [\($r.name)](\($r.url)) | [\(.messageHeadline | aman)](\(.url)) |"}]
  | sort_by(.tgl) | reverse | .[:5][].baris),
"", "### Pull request terbaru", "",
(.data.search.nodes[] | "- [\(.title | aman)](\(.url)) di [\(.repository.name)](\(.repository.url)) (\(.state | status))")
' > "$isi"

awk -v isi="$isi" '
  /^<!-- AKTIVITAS:MULAI -->/ { print; print ""; while ((getline baris < isi) > 0) print baris; print ""; lewati = 1; next }
  /^<!-- AKTIVITAS:SELESAI -->/ { lewati = 0 }
  !lewati
' README.md > "$isi.md"
cat "$isi.md" > README.md
