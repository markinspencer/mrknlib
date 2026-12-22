import json
import os
from pathlib import Path
import runpy
import sys

sys.path.insert(0, str(Path.cwd() / "tools"))
import github_issues


def local_request(token, path, payload, method="POST"):
    source = Path(os.environ["MRKNLIB_TEST_ISSUES"])
    nodes = json.loads(source.read_text(encoding="utf-8"))
    if path == "/graphql":
        return {"data": {"repository": {"issues": {"nodes": nodes, "pageInfo": {"hasNextPage": False}}}}}
    if method != "PATCH" or not path.startswith("/repos/markinspencer/mrknlib/issues/"):
        raise ValueError("Unsupported issue operation")
    number = int(path.rsplit("/", 1)[1])
    node = next(n for n in nodes if n["number"] == number)
    node["body"] = payload["body"]
    node["labels"]["nodes"] = [{"name": name} for name in payload["labels"]]
    if "assignees" in payload:
        node["assignees"]["nodes"] = [{"login": login} for login in payload["assignees"]]
    if "state" in payload:
        node["state"] = payload["state"].upper()
        node["stateReason"] = payload["state_reason"].upper()
    source.write_text(json.dumps(nodes), encoding="utf-8")
    return node


if __name__ == "__main__":
    github_issues.authentication = lambda root: None
    github_issues.request = local_request
    if sys.argv[1:2] == ["check-tasks"]:
        del sys.argv[1]
        runpy.run_path(str(Path.cwd() / "verification/check_tasks.py"), run_name="__main__")
    import workflow

    try:
        workflow.main()
    except (ValueError, OSError) as error:
        sys.exit(str(error))
