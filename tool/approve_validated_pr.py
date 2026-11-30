"""Approve verified convergence, a light-path review, or the single integration exception."""

import hashlib
import json
import os
import re
import sys
from urllib.error import HTTPError, URLError
from urllib.request import HTTPRedirectHandler, Request, build_opener


MAIN = "main"
REVIEW_CONTEXT = "PR / Independent agent reviews"
EVIDENCE_MARKER = "<!-- ponderin-review-evidence"
INTEGRATION_MARKER = "<!-- ponderin-integration-exception"
LIGHT_MARKER = "<!-- ponderin-light-review"
LIGHT_REVIEWER_FIELDS = {"profile", "instance_id", "verdict", "bloquant", "important"}
# Light path (decision 2026-11-29): documentation edits and pure deletions of
# application code or tests. Governance documents, agent instruction files and
# every executable, configuration, content or delivery path stay on the full
# four-reviewer path. Paths are compared case-insensitively because the
# repository is also checked out on case-insensitive file systems.
LIGHT_ROOT_DOCS = ("readme.md", "project_status.md", "tests.md")
LIGHT_GOVERNANCE_PREFIXES = (
    "docs/decisions/", "docs/runbooks/", "docs/pr-validation.md", "docs/nightly-e2e.md",
)
LIGHT_AGENT_FILE_STEMS = ("agents", "claude", "gemini")
LIGHT_DOC_EXTENSIONS = (".md", ".png", ".jpg", ".jpeg", ".gif", ".webp")
# patrol_test/ is excluded: E2E suites are wired by tool/e2e/matrix.py and
# scenarios.json, which no pull-request check verifies. The seed-content
# validity gate (listed in .agents/skills/seed-content/SKILL.md) and the shared
# test fixtures and helpers also keep the full gate.
LIGHT_PROTECTED_PREFIXES = (
    "test/seed/",
    "test/unit/grammar/",
    "test/integration/seed_starter_lists_test.dart",
    "test/fixtures/",
    "test/helpers/",
)
LIGHT_DELETABLE_PREFIXES = ("lib/", "test/", "test_data/")
LIGHT_MAX_FILES = 3000
INTEGRATION_BASE = "179f9ae0b34fe7c469b73d59ee4d25ef61515f9e"
INTEGRATION_CORRECTIONS = "46ec64202a4e88fda9f21c63167db7cf1232bdcf"
INTEGRATION_REPOSITORY_ID = 1126028257
INTEGRATION_DECISION = "2026-11-28-main-integration-exception"
ACTIONS_BOT = "github-actions[bot]"
ACTIONS_APP = {"id": 15368, "slug": "github-actions"}
REQUIRED_CHECKS = (
    "PR / Flutter quality",
    "PR / Provider boundaries",
    "PR / Android native build",
    "PR / iOS simulator build",
    "PR / Dependency review",
    "PR / Secret scan",
    "PR / Workflow security",
    "test",
)
REVIEWERS = {
    "pr_product_contract_reviewer",
    "pr_code_quality_reviewer",
    "pr_correctness_tests_reviewer",
    "pr_security_delivery_reviewer",
}
REPORT_FIELDS = {"cycle", "iteration", "instance_id", "verdict", "bloquant", "important"}
SHA = re.compile(r"[0-9a-f]{40}")


class ApprovalError(Exception):
    """The approval could not be verified or submitted."""


def require(condition, reason):
    if not condition:
        raise ApprovalError(reason)


def object_data(value):
    require(isinstance(value, dict), "Expected an object in GitHub response.")
    return value


def unique_keys(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "Duplicate key in review evidence.")
        result[key] = value
    return result


def evidence_description(evidence, prefix="reviews-v2:"):
    canonical = json.dumps(
        evidence, sort_keys=True, separators=(",", ":"), ensure_ascii=True
    ).encode("utf-8")
    return prefix + hashlib.sha256(canonical).hexdigest()


def validate_evidence(body, head, base):
    require(
        isinstance(body, str) and body.count(EVIDENCE_MARKER) == 1,
        "Expected exactly one review evidence marker in the pull request body.",
    )
    _, _, marked = body.partition(EVIDENCE_MARKER)
    payload, end, _ = marked.partition("-->")
    require(end, "Review evidence comment is missing its closing marker.")
    try:
        evidence = json.loads(payload, object_pairs_hook=unique_keys)
    except (ValueError, RecursionError) as exc:
        raise ApprovalError("Review evidence comment is not valid JSON.") from exc
    require(
        isinstance(evidence, dict)
        and evidence.keys() == {"head_sha", "base_sha", "review_cycle", "reviewers"},
        "Review evidence has unexpected fields.",
    )
    require(evidence["head_sha"] == head, "Review evidence is for a different head SHA.")
    require(evidence["base_sha"] == base, "Review evidence is for a different base SHA.")
    review_cycle = evidence["review_cycle"]
    require(type(review_cycle) is int and review_cycle > 0, "Review cycle must be a positive integer.")
    reviewers = evidence["reviewers"]
    require(
        isinstance(reviewers, dict) and reviewers.keys() == REVIEWERS,
        "Review evidence must include exactly the four required reviewer profiles.",
    )

    instance_ids = set()
    convergence_rounds = None
    for reports in reviewers.values():
        require(isinstance(reports, list) and len(reports) == 2, "Expected two reports per profile.")
        rounds = []
        for report in reports:
            require(
                isinstance(report, dict)
                and report.keys() in (REPORT_FIELDS, REPORT_FIELDS | {"report_text"}),
                "Review report has unexpected fields.",
            )
            cycle = report["cycle"]
            require(
                type(cycle) is int and cycle == review_cycle,
                "Review report cycle must be an integer matching the evidence review cycle.",
            )
            if "report_text" in report:
                report_text = report["report_text"]
                require(isinstance(report_text, str) and report_text.strip(), "Empty review report text.")
            require(report["verdict"] == "PROPRE", "Review verdict is not PROPRE.")
            for severity in ("bloquant", "important"):
                count = report[severity]
                require(type(count) is int and count == 0, "Review has nonzero or invalid findings.")

            iteration = report["iteration"]
            require(type(iteration) is int and 1 <= iteration <= 20, "Iteration is outside 1–20.")
            rounds.append(iteration)
            instance_id = report["instance_id"]
            require(
                isinstance(instance_id, str) and instance_id and instance_id == instance_id.strip(),
                "Review report has an invalid instance ID.",
            )
            require(instance_id not in instance_ids, "A reviewer instance was reused.")
            instance_ids.add(instance_id)

        require(rounds[1] == rounds[0] + 1, "Clean review iterations are not consecutive.")
        if convergence_rounds is None:
            convergence_rounds = rounds
        require(rounds == convergence_rounds, "Reviewer profiles did not complete the same iterations.")
    return evidence_description(evidence)


def light_path_key(path):
    """Return the case-folded path when it is a plain relative path, else None."""
    if (
        not isinstance(path, str) or not path or not path.isascii()
        or path.startswith("/") or "\\" in path
    ):
        return None
    parts = path.split("/")
    if any(part in ("", ".", "..") for part in parts):
        return None
    return path.casefold()


def is_governed_doc(key):
    """Return True for any light-path key that must keep the full gate.

    Applies to documentation and to deletions alike: governance documents,
    agent-instruction files, CODEOWNERS/CNAME and dot or underscore segments.
    """
    name = key.rsplit("/", 1)[-1]
    return (
        key.startswith(LIGHT_GOVERNANCE_PREFIXES)
        or name.startswith(LIGHT_AGENT_FILE_STEMS)
        or name in ("codeowners", "cname")
        or any(part.startswith(("_", ".")) for part in key.split("/"))
    )


def is_light_doc(path, removed=False):
    """Documentation outside governance; active formats only when removed."""
    key = light_path_key(path)
    if key is None or is_governed_doc(key):
        return False
    if "/" not in key:
        return key in LIGHT_ROOT_DOCS
    return key.startswith("docs/") and (removed or key.endswith(LIGHT_DOC_EXTENSIONS))


def is_light_deletion(entry):
    key = light_path_key(entry.get("filename"))
    return (
        entry.get("status") == "removed"
        and key is not None
        and key.startswith(LIGHT_DELETABLE_PREFIXES)
        and not key.startswith(LIGHT_PROTECTED_PREFIXES)
        and not is_governed_doc(key)
    )


def validate_light_files(api, pull, number):
    changed = pull.get("changed_files")
    require(
        type(changed) is int and 0 < changed <= LIGHT_MAX_FILES,
        "Light path needs between 1 and 3000 changed files.",
    )
    count = 0
    has_deletion = False
    for entry in api.pages(f"/pulls/{number}/files"):
        count += 1
        path = entry.get("filename")
        if is_light_deletion(entry):
            has_deletion = True
            continue
        status = entry.get("status")
        require(
            status in ("added", "modified", "removed", "renamed")
            and is_light_doc(path, removed=status == "removed"),
            f"{path!s} is outside the light path (documentation or pure deletion only).",
        )
        if status == "renamed":
            require(
                is_light_doc(entry.get("previous_filename")),
                f"{path!s} is renamed from outside the documentation tree.",
            )
    require(count == changed, "Pull request file list is incomplete for the light path.")
    return has_deletion


def validate_light_evidence(api, pull, number, head, base):
    body = pull.get("body")
    require(
        body.count(LIGHT_MARKER) == 1 and INTEGRATION_MARKER not in body,
        "Expected exactly one light review marker and no integration exception.",
    )
    _, _, marked = body.partition(LIGHT_MARKER)
    payload, end, _ = marked.partition("-->")
    require(end, "Light review comment is missing its closing marker.")
    try:
        evidence = json.loads(payload, object_pairs_hook=unique_keys)
    except (ValueError, RecursionError) as exc:
        raise ApprovalError("Light review comment is not valid JSON.") from exc
    require(
        isinstance(evidence, dict) and evidence.keys() == {"head_sha", "base_sha", "reviewer"},
        "Light review evidence has unexpected fields.",
    )
    require(evidence["head_sha"] == head, "Light review evidence is for a different head SHA.")
    require(evidence["base_sha"] == base, "Light review evidence is for a different base SHA.")
    report = evidence["reviewer"]
    require(
        isinstance(report, dict)
        and report.keys() in (LIGHT_REVIEWER_FIELDS, LIGHT_REVIEWER_FIELDS | {"report_text"}),
        "Light review report has unexpected fields.",
    )
    require(
        isinstance(report["profile"], str) and report["profile"] in REVIEWERS,
        "Light review profile is not a project reviewer.",
    )
    require(report["verdict"] == "PROPRE", "Light review verdict is not PROPRE.")
    for severity in ("bloquant", "important"):
        count = report[severity]
        require(type(count) is int and count == 0, "Light review has nonzero or invalid findings.")
    instance_id = report["instance_id"]
    require(
        isinstance(instance_id, str) and instance_id and instance_id == instance_id.strip(),
        "Light review report has an invalid instance ID.",
    )
    if "report_text" in report:
        text = report["report_text"]
        require(isinstance(text, str) and text.strip(), "Empty light review report text.")
    has_deletion = validate_light_files(api, pull, number)
    expected_profile = (
        "pr_correctness_tests_reviewer" if has_deletion else "pr_product_contract_reviewer"
    )
    require(
        report["profile"] == expected_profile,
        f"Light review must come from {expected_profile} for this file list.",
    )
    # The file list follows the live PR head: confirm it did not move while
    # the list was paginated, so eligibility describes the approved commit.
    current = api.get(f"/pulls/{number}")
    require(
        current.get("number") == number
        and object_data(current.get("head")).get("sha") == head
        and object_data(current.get("base")).get("sha") == base
        and current.get("changed_files") == pull.get("changed_files"),
        "Pull request files changed while the light path was being verified.",
    )
    return evidence_description(evidence, "light-v1:")


def approval_evidence(api, pull, number, head, base):
    body = pull.get("body")
    if isinstance(body, str) and LIGHT_MARKER in body and EVIDENCE_MARKER not in body:
        return validate_light_evidence(api, pull, number, head, base)
    if not isinstance(body, str) or INTEGRATION_MARKER not in body:
        return validate_evidence(body, head, base)
    require(
        body.count(INTEGRATION_MARKER) == 1 and EVIDENCE_MARKER not in body,
        "Expected one integration exception and no convergence evidence.",
    )
    require(number == 2 and base == INTEGRATION_BASE,
            "Integration exception is only valid for PR #2 on its original main base.")
    for branch in (pull["head"], pull["base"]):
        repository_id = object_data(branch.get("repo")).get("id")
        require(type(repository_id) is int and repository_id == INTEGRATION_REPOSITORY_ID,
                "Integration exception is for a different repository.")
    _, _, marked = body.partition(INTEGRATION_MARKER)
    payload, end, _ = marked.partition("-->")
    require(end, "Integration exception comment is missing its closing marker.")
    try:
        evidence = json.loads(payload, object_pairs_hook=unique_keys)
    except (ValueError, RecursionError) as exc:
        raise ApprovalError("Integration exception is not valid JSON.") from exc
    expected = {
        "head_sha": head,
        "base_sha": INTEGRATION_BASE,
        "decision": INTEGRATION_DECISION,
        "known_findings_commit": INTEGRATION_CORRECTIONS,
        "known_findings_resolved": True,
        "review_cycle": 2,
        "completed_passes": 10,
        "clean_rounds": 0,
    }
    require(isinstance(evidence, dict) and evidence.keys() == expected.keys(),
            "Integration exception has unexpected fields.")
    require(all(type(evidence[key]) is type(value) and evidence[key] == value
                for key, value in expected.items()),
            "Integration exception does not match the authorized decision and current SHA.")
    comparison = api.get(f"/compare/{INTEGRATION_CORRECTIONS}...{head}")
    require(
        comparison.get("status") in ("ahead", "identical")
        and object_data(comparison.get("base_commit")).get("sha") == INTEGRATION_CORRECTIONS
        and object_data(comparison.get("merge_base_commit")).get("sha") == INTEGRATION_CORRECTIONS,
        "Integration head does not contain the known-findings correction commit.",
    )
    return evidence_description(evidence, "integration-v1:")


class NoRedirects(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


class GitHub:
    def __init__(self, token, repository):
        self.token = token
        self.root = f"https://api.github.com/repos/{repository}"
        self.opener = build_opener(NoRedirects())

    def request(self, path, body=None):
        request = Request(
            self.root + path,
            data=None if body is None else json.dumps(body).encode("utf-8"),
            headers={
                "Accept": "application/vnd.github+json",
                "Authorization": f"Bearer {self.token}",
                "Content-Type": "application/json",
                "User-Agent": "ponderin-validated-pr-approval",
                "X-GitHub-Api-Version": "2022-11-28",
            },
        )
        try:
            with self.opener.open(request, timeout=20) as response:
                result = json.load(response)
                has_next = re.search(r'\brel="next"', response.headers.get("Link", "")) is not None
                return result, has_next
        except HTTPError as exc:
            raise ApprovalError(f"GitHub API returned HTTP {exc.code} for {path}.") from exc
        except (URLError, OSError, ValueError, RecursionError) as exc:
            raise ApprovalError(f"GitHub API request failed for {path}.") from exc

    def get(self, path):
        result, _ = self.request(path)
        return object_data(result)

    def pages(self, path, field=None):
        separator = "&" if "?" in path else "?"
        page = 1
        while True:
            result, has_next = self.request(f"{path}{separator}per_page=100&page={page}")
            entries = result if field is None else object_data(result).get(field)
            require(isinstance(entries, list), "Expected a list in GitHub response.")
            for entry in entries:
                yield object_data(entry)
            if not has_next:
                return
            page += 1

    def post(self, path, body):
        result, _ = self.request(path, body)
        return object_data(result)


def main_tip(api):
    ref = api.get(f"/git/ref/heads/{MAIN}")
    require(ref.get("ref") == f"refs/heads/{MAIN}", "GitHub returned an unexpected base ref.")
    target = object_data(ref.get("object"))
    sha = target.get("sha")
    require(
        target.get("type") == "commit" and isinstance(sha, str) and SHA.fullmatch(sha),
        "GitHub returned an invalid main tip.",
    )
    return sha


def validate_pull(pull, number, repository, head, base):
    require(pull.get("number") == number, "GitHub returned a different pull request.")
    require(pull.get("state") == "open" and pull.get("draft") is False, "Pull request is closed or a draft.")
    pull_head = object_data(pull.get("head"))
    pull_base = object_data(pull.get("base"))
    require(pull_base.get("ref") == MAIN, "Pull request must target main.")
    for branch in (pull_head, pull_base):
        require(
            object_data(branch.get("repo")).get("full_name") == repository,
            "Pull request must originate from this repository and target it.",
        )
    require(pull_head.get("sha") == head, "Pull request head differs from the expected SHA.")
    require(pull_base.get("sha") == base, "Pull request base differs from the current main tip.")


def validate_status(api, owner, head, description):
    # GitHub returns commit statuses in reverse chronological order.
    for status in api.pages(f"/commits/{head}/statuses"):
        if status.get("context") != REVIEW_CONTEXT:
            continue
        require(status.get("state") == "success", "Independent review status is not successful.")
        require(
            object_data(status.get("creator")).get("login") == owner,
            "Independent review status is not from the repository owner.",
        )
        require(
            status.get("description") == description,
            "Owner status does not attest to the review evidence in the pull request body.",
        )
        return
    raise ApprovalError("Independent review status is missing.")


def matches_pull(source, number, head, base):
    pulls = source.get("pull_requests")
    require(isinstance(pulls, list), "GitHub returned invalid check pull request metadata.")
    for entry in pulls:
        pull = object_data(entry)
        if pull.get("number") != number:
            continue
        pull_head = object_data(pull.get("head"))
        pull_base = object_data(pull.get("base"))
        if pull_head.get("sha") == head and pull_base.get("sha") == base and pull_base.get("ref") == MAIN:
            return True
    return False


def validate_checks(api, repository, number, head, base):
    latest = {}
    for check in api.pages(f"/commits/{head}/check-runs?filter=all", "check_runs"):
        name = check.get("name")
        if name not in REQUIRED_CHECKS:
            continue
        run_id = check.get("id")
        require(type(run_id) is int and run_id > 0, f"{name} has an invalid check run ID.")
        previous = latest.get(name)
        if previous is None or run_id > previous["id"]:
            latest[name] = check
        elif run_id == previous["id"]:
            require(check == previous, f"{name} has conflicting results for the same check run.")

    workflow_ids = {}
    workflow_runs = {}
    for name in REQUIRED_CHECKS:
        require(name in latest, f"{name} is missing.")
        check = latest[name]
        app = object_data(check.get("app"))
        require(all(app.get(key) == value for key, value in ACTIONS_APP.items()), f"{name} is not from GitHub Actions.")
        require(check.get("head_sha") == head, f"{name} is for a different head SHA.")
        require(
            check.get("status") == "completed" and check.get("conclusion") == "success",
            f"{name} has no successful latest check run.",
        )
        filename, event = ("test.yml", "push") if name == "test" else ("pr-validation.yml", "pull_request")
        workflow_path = f".github/workflows/{filename}"
        if filename not in workflow_ids:
            workflow = api.get(f"/actions/workflows/{filename}")
            workflow_id = workflow.get("id")
            require(
                workflow.get("path") == workflow_path and type(workflow_id) is int and workflow_id > 0,
                f"GitHub returned invalid metadata for {workflow_path}.",
            )
            workflow_ids[filename] = workflow_id

        details = check.get("details_url")
        match = isinstance(details, str) and re.fullmatch(
            rf"https://github\.com/{re.escape(repository)}/actions/runs/([1-9][0-9]*)/job/{check['id']}",
            details,
            flags=re.IGNORECASE,
        )
        require(match, f"{name} does not identify a GitHub Actions job in this repository.")
        run_id = int(match[1])
        if run_id not in workflow_runs:
            workflow_runs[run_id] = api.get(f"/actions/runs/{run_id}")
        run = workflow_runs[run_id]
        suite_id = object_data(check.get("check_suite")).get("id")
        require(
            type(suite_id) is int and suite_id > 0
            and run.get("id") == run_id and run.get("check_suite_id") == suite_id,
            f"{name} does not belong to the reported GitHub Actions run.",
        )
        require(
            run.get("workflow_id") == workflow_ids[filename]
            and run.get("path") == workflow_path and run.get("event") == event,
            f"{name} is not from {workflow_path} on {event}.",
        )
        require(run.get("head_sha") == head, f"{name} workflow ran on a different head SHA.")
        if event == "pull_request":
            require(
                matches_pull(check, number, head, base) and matches_pull(run, number, head, base),
                f"{name} did not validate this pull request head against the current main base.",
            )
            # GitHub can return current PR refs in pull_requests on older
            # runs. The run title captures the original event's tested pair.
            require(
                run.get("display_title") == f"PR #{number} {head} against {base}",
                f"{name} run did not record this pull request head and base in its event title.",
            )


def is_actions_approval(review, head):
    if review.get("state") != "APPROVED" or review.get("commit_id") != head:
        return False
    user = review.get("user")
    return isinstance(user, dict) and user.get("login") == ACTIONS_BOT and user.get("type") == "Bot"


def approve(api, repository, owner, number, head):
    pull_path = f"/pulls/{number}"
    reviews_path = f"{pull_path}/reviews"
    base = main_tip(api)
    pull = api.get(pull_path)
    validate_pull(pull, number, repository, head, base)
    description = approval_evidence(api, pull, number, head, base)
    validate_status(api, owner, head, description)
    validate_checks(api, repository, number, head, base)
    if any(is_actions_approval(review, head) for review in api.pages(reviews_path)):
        return False

    require(main_tip(api) == base, "Main advanced while approval was being verified.")
    validate_status(api, owner, head, description)
    pull = api.get(pull_path)
    validate_pull(pull, number, repository, head, base)
    require(
        approval_evidence(api, pull, number, head, base) == description,
        "Review evidence changed while approval was being verified.",
    )
    if description.startswith("integration-v1:"):
        attestation = (
            "the owner's explicit one-time PR #2 integration exception and resolution of known "
            "findings. Independent reviews stopped after cycle 2 pass 10 with zero clean rounds; "
            "no review convergence is claimed"
        )
    elif description.startswith("light-v1:"):
        attestation = (
            "that every changed file is documentation or a pure deletion of application code "
            "or tests, and the repository owner's attestation of one clean independent review. "
            "No four-reviewer convergence is claimed"
        )
    else:
        attestation = (
            "the repository owner's attestation of two consecutive clean rounds by all four "
            "independent reviewer profiles"
        )
    review = api.post(
        reviews_path,
        {
            "event": "APPROVE",
            "commit_id": head,
            "body": f"GitHub Actions verified the required CI checks and {attestation}."
            f"\n\nEvidence: `{description}`.",
        },
    )
    require(is_actions_approval(review, head), "GitHub did not confirm an Actions approval for the expected SHA.")
    return True


def main():
    try:
        token = os.environ.get("GITHUB_TOKEN")
        repository = os.environ.get("GITHUB_REPOSITORY", "")
        owner = os.environ.get("GITHUB_REPOSITORY_OWNER", "")
        number = os.environ.get("APPROVAL_PULL_NUMBER", "")
        head = os.environ.get("APPROVAL_EXPECTED_HEAD", "").lower()
        require(token, "Missing GitHub Actions token.")
        require(
            re.fullmatch(r"[A-Za-z0-9-]+/[A-Za-z0-9_.-]+", repository)
            and repository.partition("/")[0] == owner,
            "Invalid GitHub repository or repository owner.",
        )
        require(re.fullmatch(r"[1-9][0-9]{0,9}", number), "Expected a positive pull request number.")
        require(SHA.fullmatch(head), "Expected a full 40-character head SHA.")
        submitted = approve(GitHub(token, repository), repository, owner, int(number), head)
    except ApprovalError as exc:
        print(f"Approval failed: {exc}", file=sys.stderr)
        return 1

    if submitted:
        print(f"Approved pull request #{number} at {head}.")
    else:
        print(f"An Actions approval already exists for pull request #{number} at {head}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
