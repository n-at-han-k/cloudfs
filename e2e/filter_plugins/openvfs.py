# Filters for turning CLI output into real data structures.
from __future__ import annotations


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
        return {"cli_table": cli_table}
