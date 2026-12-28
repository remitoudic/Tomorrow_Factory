#!/usr/bin/env python3
"""
fetch_todo_items.py
Helper script to fetch items from the TODO column of a GitHub Projects (v2) board.
Usage:
    python3 fetch_todo_items.py --url "https://github.com/users/example-org/projects/1"
    python3 fetch_todo_items.py --owner "example-org" --project 1 --owner-type "user"
"""

import argparse
import json
import re
import subprocess
import sys
from typing import Any, Dict, List, Optional


def run_gh_command(cmd: List[str]) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)


def parse_project_url(url: str) -> Dict[str, Any]:
    # Match patterns like:
    # https://github.com/users/{owner}/projects/{number}
    # https://github.com/orgs/{owner}/projects/{number}
    match = re.search(r"github\.com/(users|orgs)/([^/]+)/projects/(\d+)", url)
    if not match:
        raise ValueError(
            f"Invalid GitHub Project URL: '{url}'. Expected format: "
            "https://github.com/(users|orgs)/<owner>/projects/<number>"
        )
    owner_type_raw, owner, number_str = match.groups()
    owner_type = "user" if owner_type_raw == "users" else "organization"
    return {
        "owner": owner,
        "owner_type": owner_type,
        "project_number": int(number_str),
    }


def fetch_items_via_cli(owner: str, project_number: int) -> Optional[List[Dict[str, Any]]]:
    """Attempts to fetch project items via `gh project item-list`."""
    cmd = [
        "gh",
        "project",
        "item-list",
        str(project_number),
        "--owner",
        owner,
        "--format",
        "json",
    ]
    res = run_gh_command(cmd)
    if res.returncode == 0 and res.stdout.strip():
        try:
            data = json.loads(res.stdout)
            if isinstance(data, dict) and "items" in data:
                return data["items"]
            if isinstance(data, list):
                return data
        except json.JSONDecodeError:
            pass
    return None


def fetch_items_via_graphql(owner: str, owner_type: str, project_number: int) -> List[Dict[str, Any]]:
    """Fetches project items using GitHub GraphQL API via `gh api graphql`."""
    query = """
    query($login: String!, $number: Int!) {
      TARGET(login: $login) {
        projectV2(number: $number) {
          title
          items(first: 100) {
            nodes {
              id
              fieldValues(first: 20) {
                nodes {
                  ... on ProjectV2ItemFieldSingleSelectValue {
                    name
                    field {
                      ... on ProjectV2SingleSelectField {
                        name
                      }
                    }
                  }
                  ... on ProjectV2ItemFieldTextValue {
                    text
                    field {
                      ... on ProjectV2Field {
                        name
                      }
                    }
                  }
                }
              }
              content {
                __typename
                ... on Issue {
                  number
                  title
                  body
                  url
                  state
                  labels(first: 10) {
                    nodes {
                      name
                    }
                  }
                }
                ... on DraftIssue {
                  title
                  body
                }
                ... on PullRequest {
                  number
                  title
                  body
                  url
                  state
                }
              }
            }
          }
        }
      }
    }
    """
    target_field = "user" if owner_type == "user" else "organization"
    query_str = query.replace("TARGET", target_field)

    cmd = [
        "gh",
        "api",
        "graphql",
        "-f",
        f"query={query_str}",
        "-F",
        f"login={owner}",
        "-F",
        f"number={project_number}",
    ]

    res = run_gh_command(cmd)
    if res.returncode != 0:
        # If user target failed, try organization as fallback (or vice versa)
        alt_field = "organization" if target_field == "user" else "user"
        alt_query_str = query.replace("TARGET", alt_field)
        cmd_alt = [
            "gh",
            "api",
            "graphql",
            "-f",
            f"query={alt_query_str}",
            "-F",
            f"login={owner}",
            "-F",
            f"number={project_number}",
        ]
        res_alt = run_gh_command(cmd_alt)
        if res_alt.returncode == 0:
            res = res_alt
        else:
            raise RuntimeError(
                f"Failed to fetch GitHub project GraphQL data.\n"
                f"Error: {res.stderr.strip()}\n"
                f"Note: Ensure your GitHub CLI token has `read:project` scope by running:\n"
                f"  gh auth refresh -s read:project"
            )

    data = json.loads(res.stdout)
    target_data = (
        data.get("data", {}).get(target_field)
        or data.get("data", {}).get("organization")
        or data.get("data", {}).get("user")
    )
    if not target_data or not target_data.get("projectV2"):
        raise ValueError(f"Project #{project_number} for '{owner}' not found or inaccessible.")

    raw_items = target_data["projectV2"]["items"]["nodes"]
    parsed_items = []

    for item in raw_items:
        status_name = ""
        for fv in item.get("fieldValues", {}).get("nodes", []):
            field_meta = fv.get("field", {})
            if field_meta.get("name", "").lower() in ("status", "column"):
                status_name = fv.get("name") or fv.get("text") or ""
                break

        content = item.get("content") or {}
        typename = content.get("__typename", "")

        labels = [l.get("name") for l in content.get("labels", {}).get("nodes", [])] if "labels" in content else []

        parsed_items.append({
            "id": item.get("id"),
            "status": status_name,
            "type": typename,
            "number": content.get("number"),
            "title": content.get("title", ""),
            "body": content.get("body", ""),
            "url": content.get("url", ""),
            "state": content.get("state", ""),
            "labels": labels,
        })

    return parsed_items


def is_todo_status(status_str: str) -> bool:
    if not status_str:
        return False
    clean = status_str.strip().lower()
    # matches 'todo', 'to-do', 'to do', 'backlog', 'to_do'
    return bool(re.search(r"\bto[-\s_]?do\b", clean) or clean == "backlog")


def main():
    parser = argparse.ArgumentParser(description="Fetch TODO items from a GitHub Project v2 board.")
    parser.add_argument("--url", help="Project URL, e.g. https://github.com/users/example-org/projects/1")
    parser.add_argument("--owner", help="Owner login (user or org)")
    parser.add_argument("--owner-type", choices=["user", "organization"], default="user", help="Owner type")
    parser.add_argument("--project", type=int, help="Project number")
    parser.add_argument("--all-statuses", action="store_true", help="Return items from all columns instead of only TODO")
    args = parser.parse_args()

    if args.url:
        params = parse_project_url(args.url)
        owner = params["owner"]
        owner_type = params["owner_type"]
        project_number = params["project_number"]
    elif args.owner and args.project:
        owner = args.owner
        owner_type = args.owner_type
        project_number = args.project
    else:
        parser.error("Either --url or both --owner and --project must be specified.")

    items = []
    # 1. Try GraphQL first as it reliably yields fieldValues + content details
    try:
        items = fetch_items_via_graphql(owner, owner_type, project_number)
    except Exception as e_gql:
        # 2. Fallback to CLI format
        cli_items = fetch_items_via_cli(owner, project_number)
        if cli_items:
            for it in cli_items:
                status_val = it.get("status", "")
                content = it.get("content", {})
                items.append({
                    "id": it.get("id"),
                    "status": status_val,
                    "type": it.get("type", "Issue"),
                    "number": it.get("number") or content.get("number"),
                    "title": it.get("title", ""),
                    "body": it.get("body", ""),
                    "url": it.get("url", ""),
                    "labels": it.get("labels", []),
                })
        else:
            sys.stderr.write(f"Error fetching items: {e_gql}\n")
            sys.exit(1)

    if not args.all_statuses:
        filtered = [item for item in items if is_todo_status(item.get("status", ""))]
        # If no explicit "TODO" column was found, look for similar variants
        if not filtered:
            all_statuses = list({item.get("status") for item in items if item.get("status")})
            sys.stderr.write(f"Notice: No items explicitly matched 'TODO'. Available columns: {all_statuses}\n")
            for item in items:
                st = (item.get("status") or "").lower()
                if any(x in st for x in ["todo", "to-do", "to do", "new", "open", "backlog", "ready"]):
                    filtered.append(item)
    else:
        filtered = items

    print(json.dumps(filtered, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
