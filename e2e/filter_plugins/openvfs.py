# Filters for turning declared state and CLI output into real data structures.
from __future__ import annotations


def cli_calls(cli):
    """Normalise a declared `client.cli` into an ordered list of calls.

    Accepts, in declaration order:
      {mount: {add: {}, up: {}}}   a command and its actions
      {logs: {lines: 50}}          a command and its arguments
      {mount.ls: {}}               a dotted command path
      [mount.ls, status]           bare command paths
      [{mount.ls: {}}]             single-entry mappings

    A value is read as actions when every one of its own values is a mapping
    (or null), which arguments never are.
    """
    out = []

    def add(cmd, value):
        value = value or {}
        if value and all(v is None or isinstance(v, dict) for v in value.values()):
            for action, args in value.items():
                out.append({"cmd": "%s.%s" % (cmd, action), "args": args or {}})
        else:
            out.append({"cmd": cmd, "args": value})

    if isinstance(cli, (list, tuple)):
        for item in cli:
            if isinstance(item, dict):
                for cmd, value in item.items():
                    add(cmd, value)
            else:
                out.append({"cmd": item, "args": {}})
    else:
        for cmd, value in (cli or {}).items():
            add(cmd, value)

    return out


def cli_table(stdout, columns):
    """Rows of a tabwriter table (`status`, `mount ls`), minus its header."""
    rows = []
    for line in (stdout or "").splitlines()[1:]:
        fields = line.split()
        if fields:
            rows.append(dict(zip(columns, fields)))
    return rows


class FilterModule(object):
    def filters(self):
        return {"cli_calls": cli_calls, "cli_table": cli_table}
