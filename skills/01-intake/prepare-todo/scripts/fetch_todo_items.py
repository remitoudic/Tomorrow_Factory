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


CLI_FALLBACK_LIMIT = 1000


class PaginationError(RuntimeError):
    """Raised when a subsequent GraphQL page fails during pagination."""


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


def fetch_items_via_cli(
    owner: str, project_number: int, limit: int = CLI_FALLBACK_LIMIT
) -> Optional[List[Dict[str, Any]]]:
    """Attempts to fetch project items via `gh project item-list`."""
    cmd = [
        "gh",
        "project",
        "item-list",
        str(project_number),
        "--owner",
        owner,
        "--limit",
        str(limit),
        "--format",
        "json",
    ]
    res = run_gh_command(cmd)
    if res.returncode == 0 and res.stdout.strip():
        try:
            data = json.loads(res.stdout)
            items_list: Optional[List[Dict[str, Any]]] = None
            if isinstance(data, dict) and "items" in data:
                items_list = data["items"]
            elif isinstance(data, list):
                items_list = data
            if items_list is not None:
                if len(items_list) >= limit:
                    sys.stderr.write(
                        f"WARN: gh project item-list reached limit ({limit}); "
                        "the list may be incomplete.\n"
                    )
                return items_list
        except json.JSONDecodeError:
            pass
    return None


def _parse_graphql_items(raw_items: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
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

        labels = (
            [lbl.get("name") for lbl in content.get("labels", {}).get("nodes", [])]
            if "labels" in content
            else []
        )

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


def fetch_items_via_graphql(owner: str, owner_type: str, project_number: int) -> List[Dict[str, Any]]:
    """Fetches all project items across pages using GitHub GraphQL API via `gh api graphql`."""
    query = """
    query($login: String!, $number: Int!, $after: String) {
      TARGET(login: $login) {
        projectV2(number: $number) {
          title
          items(first: 100, after: $after) {
            pageInfo {
              hasNextPage
              endCursor
            }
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
    resolved_field: Optional[str] = None
    after: Optional[str] = None
    seen_cursors = set()
    parsed_items: List[Dict[str, Any]] = []

    while True:
        active_field = resolved_field or target_field
        query_str = query.replace("TARGET", active_field)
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
        if after is not None:
            cmd.extend(["-f", f"after={after}"])

        res = run_gh_command(cmd)
        if res.returncode != 0:
            if after is None and resolved_field is None:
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
                    resolved_field = alt_field
                else:
                    raise RuntimeError(
                        f"Failed to fetch GitHub project GraphQL data.\n"
                        f"Error: {res.stderr.strip()}\n"
                        f"Note: Ensure your GitHub CLI token has `read:project` scope by running:\n"
                        f"  gh auth refresh -s read:project"
                    )
            else:
                raise PaginationError(
                    f"Failed to fetch subsequent GraphQL page (cursor={after}): {res.stderr.strip()}"
                )
        elif resolved_field is None:
            resolved_field = active_field

        try:
            data = json.loads(res.stdout)
        except json.JSONDecodeError as exc:
            if after is not None:
                raise PaginationError(f"Invalid JSON on page cursor={after}: {exc}") from exc
            raise

        if after is not None and data.get("errors"):
            raise PaginationError(f"GraphQL error on page cursor={after}: {data['errors']}")

        target_data = (
            data.get("data", {}).get(resolved_field)
            or data.get("data", {}).get("organization")
            or data.get("data", {}).get("user")
        )
        if not target_data or not target_data.get("projectV2"):
            msg = f"Project #{project_number} for '{owner}' not found or inaccessible."
            if after is not None:
                raise PaginationError(msg)
            raise ValueError(msg)

        items_conn = target_data["projectV2"]["items"]
        parsed_items.extend(_parse_graphql_items(items_conn.get("nodes", [])))

        page_info = items_conn.get("pageInfo") or {}
        if page_info.get("hasNextPage"):
            next_cursor = page_info.get("endCursor")
            if not next_cursor or next_cursor in seen_cursors:
                raise PaginationError(
                    f"Invalid pagination cursor '{next_cursor}' while hasNextPage is true."
                )
            seen_cursors.add(next_cursor)
            after = next_cursor
        else:
            break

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
    except PaginationError as e_page:
        sys.stderr.write(f"Error fetching project pages: {e_page}\n")
        sys.exit(1)
    except Exception as e_gql:
        # 2. Fallback to CLI format (only when the initial request failed)
        cli_items = fetch_items_via_cli(owner, project_number)
        if cli_items is not None:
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
