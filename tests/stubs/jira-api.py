#!/usr/bin/env python3
# Stub Jira api script: `jira-api.py get <rest path>`. Calls are appended to $JIRA_LOG; JIRA_FAIL=1 makes every call fail.
# JIRA_KEYS: comma list of the tickets that exist; an issue path for any other key fails (like a missing ticket). Unset: every ticket exists.
import json, os, re, sys
if os.environ.get("JIRA_LOG"):
    open(os.environ["JIRA_LOG"], "a").write(" ".join(sys.argv[1:]) + "\n")
if os.environ.get("JIRA_FAIL"):
    sys.exit(1)
path = sys.argv[2]
m = re.match(r"/rest/api/3/issue/([^/?]+)", path)
if "JIRA_KEYS" in os.environ and m and m.group(1) not in os.environ["JIRA_KEYS"].split(","):
    print("stub jira: no such ticket", file=sys.stderr)
    sys.exit(1)
if path.endswith("/comment") or "/comment?" in path:
    print(json.dumps({"comments": [{"id": "10", "author": {"displayName": "Pat"}}]}))
else:
    print(json.dumps({"fields": {"status": {"name": "In Review"}, "summary": "Fix the thing"}}))
