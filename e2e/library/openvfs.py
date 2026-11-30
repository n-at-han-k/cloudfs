#!/usr/bin/python
# A step calls a CLI command: the module asks the binary for its own command
# tree (`openvfs spec`), builds the argv for the named command from `args` and
# `defaults`, runs it, and returns the parsed output.
from __future__ import annotations

import json

from ansible.module_utils.basic import AnsibleModule

DOCUMENTATION = r"""
module: openvfs
short_description: Run an openvfs CLI command described by the CLI's own spec
options:
  binary:
    description: Path to the openvfs binary.
    type: path
    required: true
  command:
    description: Dotted command path, as `openvfs spec` reports it (e.g. mount.add).
    type: str
    required: true
  args:
    description:
      - Values for the command's positional placeholders and flags, flag names
        with dashes as underscores. Every key must belong to this command, so a
        flag renamed in the CLI fails the step instead of being dropped.
    type: dict
    default: {}
  defaults:
    description:
      - A pool of values used the same way as C(args), except that keys which
        do not belong to this command are ignored.
    type: dict
    default: {}
  stdin:
    description: Written to the command's stdin, overriding what the spec implies.
    type: str
  expect_rc:
    description: The exit code the command must return.
    type: int
    default: 0
  spec:
    description: A file holding `openvfs spec` output, instead of asking the binary.
    type: path
"""

RETURN = r"""
argv:    { description: The argv that ran, type: list }
rc:      { description: Its exit code, type: int }
stdout:  { description: Its standard output, type: str }
stderr:  { description: Its standard error, type: str }
json:    { description: stdout parsed, when it is JSON, type: raw }
fields:  { description: stdout parsed, when it is `key: value` lines, type: dict }
"""


def flatten(node, out):
    """Collect every leaf command of the spec tree by its dotted path."""
    if node.get("commands"):
        for sub in node["commands"]:
            flatten(sub, out)
    elif node.get("path"):
        out[node["path"]] = node
    return out


def as_word(value):
    if isinstance(value, bool):
        return "true" if value else "false"
    return str(value)


def is_true(value):
    if isinstance(value, bool):
        return value
    return str(value).strip().lower() in ("true", "yes", "1")


def build_argv(module, spec, args, defaults):
    """argv for one command: its words, its positionals, then the flags set."""
    pool = dict(defaults)
    pool.update(args)

    argv = spec["path"].split(".")
    for name in spec["args"]:
        if name not in pool:
            module.fail_json(msg="%s needs a value for <%s>" % (spec["path"], name))
        argv.append(as_word(pool[name]))

    flags = {f["name"]: f for f in spec["flags"]}
    for name, flag in flags.items():
        key = name.replace("-", "_")
        if key not in pool:
            continue
        if flag["type"] == "bool":
            if is_true(pool[key]):
                argv.append("--" + name)
        else:
            argv.extend(["--" + name, as_word(pool[key])])

    # Keys the caller asked for explicitly must mean something to this command.
    known = set(spec["args"]) | {n.replace("-", "_") for n in flags}
    unknown = sorted(set(args) - known)
    if unknown:
        module.fail_json(
            msg="%s has no such argument: %s" % (spec["path"], ", ".join(unknown)),
            known=sorted(known),
        )

    return argv


def parse(stdout):
    """The CLI prints either JSON or `key: value` lines."""
    text = stdout.strip()
    out = {"json": None, "fields": {}}
    if text[:1] in ("{", "["):
        try:
            out["json"] = json.loads(text)
            return out
        except ValueError:
            pass

    for line in text.splitlines():
        if ": " in line or line.endswith(":"):
            key, _, value = line.partition(":")
            out["fields"][key.strip()] = value.strip()
    return out


def main():
    module = AnsibleModule(
        argument_spec=dict(
            binary=dict(type="path", required=True),
            command=dict(type="str", required=True),
            args=dict(type="dict", default={}),
            defaults=dict(type="dict", default={}),
            stdin=dict(type="str", no_log=True),
            expect_rc=dict(type="int", default=0),
            spec=dict(type="path"),
        ),
        supports_check_mode=False,
    )

    binary = module.params["binary"]
    if module.params["spec"]:
        with open(module.params["spec"]) as handle:
            tree = json.load(handle)
    else:
        rc, out, err = module.run_command([binary, "spec"])
        if rc != 0:
            module.fail_json(msg="%s spec failed: %s" % (binary, err.strip()), rc=rc)
        tree = json.loads(out)

    commands = flatten(tree, {})
    name = module.params["command"]
    if name not in commands:
        module.fail_json(msg="no such command: %s" % name, known=sorted(commands))

    spec = commands[name]
    args = {k: v for k, v in module.params["args"].items() if k != "rc"}
    argv = build_argv(module, spec, args, module.params["defaults"])

    stdin = module.params["stdin"]
    wants = (spec.get("annotations") or {}).get("stdin")
    if stdin is None and wants:
        pool = dict(module.params["defaults"])
        pool.update(args)
        for key in (wants, "remote_pass", "password"):
            if key in pool:
                stdin = as_word(pool[key])
                break
        if stdin is None:
            module.fail_json(msg="%s reads %s from stdin, but none was given" % (name, wants))

    rc, out, err = module.run_command([binary] + argv, data=stdin)
    result = dict(argv=[binary] + argv, rc=rc, stdout=out, stderr=err, changed=True)
    result.update(parse(out))

    if rc != module.params["expect_rc"]:
        module.fail_json(
            msg="openvfs %s exited %d, expected %d" % (name, rc, module.params["expect_rc"]),
            **result
        )

    module.exit_json(**result)


if __name__ == "__main__":
    main()
