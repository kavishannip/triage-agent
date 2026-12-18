import ballerina/log;
import ballerinax/trigger.github;

listener github:Listener githubListener = new ({webhookSecret: string `${webhookSecret}`}, 8090);

service github:IssuesService on githubListener {
    remote function onReopened(github:IssuesEvent payload) returns error? {
    }

    remote function onTransferred(github:IssuesEvent payload) returns error? {
    }

    remote function onUnpinned(github:IssuesEvent payload) returns error? {
    }

    remote function onAssigned(github:IssuesEvent payload) returns error? {
    }

    remote function onMilestoned(github:IssuesEvent payload) returns error? {
    }

    remote function onLabeled(github:IssuesEvent payload) returns error? {
    }

    remote function onOpened(github:IssuesEvent payload) returns error? {
        _ = start self.runAgentOnOpened(payload);
    }

    remote function onPinned(github:IssuesEvent payload) returns error? {
    }

    remote function onTyped(github:IssuesEvent payload) returns error? {
    }

    remote function onEdited(github:IssuesEvent payload) returns error? {
    }

    remote function onUntyped(github:IssuesEvent payload) returns error? {
    }

    remote function onDemilestoned(github:IssuesEvent payload) returns error? {
    }

    remote function onLocked(github:IssuesEvent payload) returns error? {
    }

    remote function onUnassigned(github:IssuesEvent payload) returns error? {
    }

    remote function onUnlocked(github:IssuesEvent payload) returns error? {
    }

    remote function onUnlabeled(github:IssuesEvent payload) returns error? {
    }

    remote function onClosed(github:IssuesEvent payload) returns error? {
    }

    remote function onDeleted(github:IssuesEvent payload) returns error? {
    }

    function runAgentOnOpened(github:IssuesEvent payload) {
        string|error result = Triage\ Agent.run(string `A new GitHub issue was opened. You are TriageTalk, an issue triage assistant. Triage it in this order.

1. Duplicates: call searchIssues with the main keywords from the title. If an open issue clearly describes the same problem, comment with a link to it, add the duplicate label, close the issue as not_planned, send a one line text with sendTelegramText, and stop.

2. Classify: decide if it is a bug, enhancement, or question. Use updateIssue to apply exactly one of those labels.

3. Missing details (bugs only): a bug needs steps to reproduce, plus either expected vs actual result or an error or log. If any are missing, comment with 2 or 3 short specific questions, add the needs-info label, then wait for the reporter's reply (reporterReply). Do not guess. When the reply arrives, use it, remove needs-info, and continue.

4. Severity: urgent only if it involves a crash, a security problem, or data loss. Add the critical label for urgent issues. If unsure, treat it as normal.

5. Notify the maintainer: for urgent issues call sendVoiceBriefing with a spoken script of at most 500 characters (issue number, one sentence on the problem, actions taken, plain words, no URLs or code). For normal issues call sendTelegramText with one line: issue number, title, labels.

6. Finish with one short summary comment on the issue.

Rules: start every GitHub comment with "[TriageTalk]". Only use these labels: bug, enhancement, question, needs-info, critical, duplicate. Never close an issue unless it is a confirmed duplicate. Do not repeat an action already done. Keep comments under 120 words. Never include secrets in any message.

Event payload:
${payload.toJsonString()}`);
        if result is error {
            log:printError("Agent run failed", result);
            return;
        }
        log:printInfo("Agent started", instanceId = result);
    }
}

service github:IssueCommentService on githubListener {
    remote function onEdited(github:IssueCommentEvent payload) returns error? {
    }

    remote function onPinned(github:IssueCommentEvent payload) returns error? {
    }

    remote function onDeleted(github:IssueCommentEvent payload) returns error? {
    }

    remote function onCreated(github:IssueCommentEvent payload) returns error? {
        _ = start self.runAgentOnCreated(payload);
    }

    remote function onUnpinned(github:IssueCommentEvent payload) returns error? {
    }

    function runAgentOnCreated(github:IssueCommentEvent payload) {
        string|error result = Triage\ Agent.run(string `A comment was added to an issue. Ignore it if the comment starts with "[TriageTalk]", if it was written by a bot, or if the commenter is not the issue's author. Otherwise, find the waiting triage run for the same repository and issue number, and send the comment text to it as the reporterReply event. If no run is waiting for this issue, do nothing.

Event payload:
${payload.toJsonString()}`);
        if result is error {
            log:printError("Agent run failed", result);
            return;
        }
        log:printInfo("Agent started", instanceId = result);
    }
}

