from dataclasses import dataclass
import re
from secrets import token_hex
from unicodedata import combining, normalize


KINDS = ("feat", "fix", "perf", "refactor", "test", "docs", "build", "ci", "chore", "revert")
DEFAULT_KINDS = {
    "type: feature": "feat",
    "type: bug": "fix",
    "type: infrastructure": "chore",
    "type: documentation": "docs",
    "type: review": "test",
}
MAX_SLUG_LENGTH = 48
ISSUE_NUMBER = r"[1-9][0-9]*"
KEBAB = r"[a-z0-9]+(?:-[a-z0-9]+)*"
KIND = "|".join(KINDS)
WORKER_BRANCH = re.compile(
    rf"codex/(?:{KIND})/(?P<issue>{ISSUE_NUMBER})-(?P<slug>{KEBAB})-[a-f0-9]{{8}}"
)
COMMIT_SUBJECT = re.compile(
    rf"(?P<kind>{KIND})\((?P<scope>{KEBAB})\)!?: "
    rf"(?P<description>\S(?:.*\S)?) \(#(?P<issue>{ISSUE_NUMBER})\)"
)
BREAKING_FOOTER = re.compile(r"^[ \t]*BREAKING[ -]CHANGE:", re.MULTILINE)
REPOSITORY = r"[a-z0-9-]+/[a-z0-9_.-]+"
CLOSING_REFERENCE = re.compile(
    r"\b(?:close[sd]?|fix(?:es|ed)?|resolve[sd]?)(?:[ \t]*:\s*|\s+)"
    rf"(?:GH-|(?:{REPOSITORY})?#|<?(?:https?://)?(?:www\.)?github\.com/{REPOSITORY}/issues/)"
    r"[0-9]+(?!\w)",
    re.IGNORECASE,
)


@dataclass(frozen=True, slots=True)
class Commit:
    kind: str
    scope: str
    description: str
    issue: str
    breaking: bool


def worker_branch(issue: str, title: str, labels: tuple[str, ...], kind: str | None = None) -> str:
    if not re.fullmatch(ISSUE_NUMBER, issue):
        raise ValueError("Use a positive GitHub issue number without a prefix or leading zero.")
    if kind is None:
        kind = next((default for label, default in DEFAULT_KINDS.items() if label in labels), "chore")
    if kind not in KINDS:
        raise ValueError(f"Unknown branch kind {kind!r}. Choose from {', '.join(KINDS)}.")
    decomposed = normalize("NFKD", title).casefold()
    unaccented = "".join(char for char in decomposed if not combining(char))
    slug = re.sub(r"[^a-z0-9]+", "-", unaccented).strip("-")
    slug = slug[:MAX_SLUG_LENGTH].rstrip("-") or "task"
    return f"codex/{kind}/{issue}-{slug}-{token_hex(4)}"


def valid_worker_branch(branch: str, issue: str) -> bool:
    match = WORKER_BRANCH.fullmatch(branch)
    return match is not None and match["issue"] == issue and len(match["slug"]) <= MAX_SLUG_LENGTH


def reject_closing_references(message: str) -> None:
    match = CLOSING_REFERENCE.search(message)
    if match is not None:
        raise ValueError(f"Replace the closing reference {match[0]!r} with a neutral 'Refs:' reference.")


def marks_breaking_change(message: str) -> bool:
    return re.match(r"^[^:\r\n]+!:", message) is not None or BREAKING_FOOTER.search(message) is not None


def parse_commit(message: str, expected_issue: str | None = None) -> Commit:
    reject_closing_references(message)
    subject = message.partition("\n")[0]
    match = COMMIT_SUBJECT.fullmatch(subject.removesuffix("\r"))
    if match is None:
        kinds = ", ".join(KINDS)
        raise ValueError(
            "Use '<type>(<lowercase-kebab-scope>)[!]: <description> (#<issue>)' as the commit subject. "
            f"Choose a type from {kinds} and use a positive issue number without a leading zero."
        )
    if expected_issue is not None and match["issue"] != expected_issue:
        raise ValueError(
            f"Reference assigned issue #{expected_issue} in the commit subject, which has #{match['issue']}."
        )
    return Commit(match["kind"], match["scope"], match["description"], match["issue"], marks_breaking_change(message))
