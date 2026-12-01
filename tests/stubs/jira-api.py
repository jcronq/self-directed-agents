#!/usr/bin/env python3
# Stub Jira api script: `jira-api.py get <rest path>`. Calls are appended to $JIRA_LOG; JIRA_FAIL=1 makes every call fail.
import json, os, sys
if os.environ.get("JIRA_LOG"):
    open(os.environ["JIRA_LOG"], "a").write(" ".join(sys.argv[1:]) + "\n")
if os.environ.get("JIRA_FAIL"):
    sys.exit(1)
path = sys.argv[2]
if path.endswith("/comment") or "/comment?" in path:
    print(json.dumps({"comments": [{"id": "10", "author": {"displayName": "Pat"}}]}))
else:
    print(json.dumps({"fields": {"status": {"name": "In Review"}, "summary": "Fix the thing"}}))
