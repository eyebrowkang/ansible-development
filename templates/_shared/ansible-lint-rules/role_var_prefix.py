"""An ansible-lint rule: every variable a role's tasks and handlers set carries the role's prefix.

`register` and `set_fact` win over a task's own `vars`. A role that uses a short name takes the
value of the playbook's variable of that name, or leaves its own behind for the playbook; nothing
fails. ansible-lint's var-naming doesn't look at `vars`, nor at a role that is its own repository.

From the ansible-development scaffold: change it there, `copier update` brings it here.
"""

from __future__ import annotations

from functools import cache
from pathlib import Path
from typing import TYPE_CHECKING, Any

import yaml
from ansiblelint.constants import ANNOTATION_KEYS
from ansiblelint.rules import AnsibleLintRule

if TYPE_CHECKING:
    from ansiblelint.errors import MatchError
    from ansiblelint.file_utils import Lintable
    from ansiblelint.utils import Task


@cache
def metadata(path: str) -> dict[str, Any]:
    """The content of a metadata file, empty when there is none."""
    file = Path(path)
    return (yaml.safe_load(file.read_text(encoding="utf-8")) or {}) if file.is_file() else {}


def names_set(task: Task) -> list[tuple[str, str]]:
    """Each variable the task sets, with the keyword that sets it."""
    module = task["action"]["__ansible_module__"].rsplit(".", 1)[-1]
    names = []
    # include_role's vars are the other role's: var-naming checks those.
    if module not in ("include_role", "import_role"):
        names += [("vars", name) for name in task.get("vars") or {}]
    if module == "set_fact":
        names += [("set_fact", name) for name in task["action"] if name != "cacheable" and not name.startswith("__ansible_")]
    register = task.get("register") or []
    names += [("register", name) for name in ([register] if isinstance(register, str) else register)]
    return [(keyword, name) for keyword, name in names if name not in ANNOTATION_KEYS]


class RoleVarPrefixRule(AnsibleLintRule):
    """Variables a role's tasks set should carry the role's prefix."""

    id = "role-var-prefix"
    description = "A variable without the role's prefix can take the value of the playbook's variable of that name."
    severity = "HIGH"
    tags = ["idiom"]
    version_changed = "26.0.0"

    def prefix(self, file: Lintable) -> str | None:
        """The prefix for a role's task or handler file, None for every other file."""
        parts = file.path.parts
        if parts[0] in ("tasks", "handlers"):  # the repository is the role
            role = metadata("meta/main.yml").get("galaxy_info", {}).get("role_name")
            return f"{role}_" if role else None
        if len(parts) < 4 or parts[0] != "roles" or parts[2] not in ("tasks", "handlers"):
            return None
        # A collection that leaves var-naming's own check on uses the bare role name, as it wants.
        if self.options and "var-naming[no-role-prefix]" in self.options.skip_list:
            return f"{metadata('galaxy.yml').get('name', '')}_{parts[1]}_"
        return f"{parts[1]}_"

    def matchtask(self, task: Task, file: Lintable | None = None) -> list[MatchError]:
        """Report each variable without the prefix. Leading underscores are fine."""
        prefix = self.prefix(file) if file else None
        if not prefix:
            return []
        return [
            self.create_matcherror(f"{name} ({keyword}) should start with {prefix}", lineno=task.line, filename=file)
            for keyword, name in names_set(task)
            if "{{" not in name and not name.lstrip("_").startswith((prefix, "ansible_"))
        ]
