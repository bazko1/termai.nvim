echo "$@"
printf 'Lorem ipsum dolor sit amet,\n%.0s' {1..50}

cat <<EOF
──────────────────────────────────────────────────────────────────────────────────────────
 Bash command

   gh pr view 1458 --json headRefOid -q .headRefOid
   Get PR head SHA

 This command requires approval

 Do you want to proceed?
 ❯ 1. Yes
   2. Yes, and don’t ask again for: gh pr *
   3. No

 Esc to cancel · Tab to amend · ctrl+e to explain
EOF

# Enter to select · ↑/↓ to navigate · Esc to cancel
# Do you want to make this edit to claude.lua?

bash
