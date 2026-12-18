import ballerina/log;
import ballerinax/trigger.github;

listener github:Listener githubListener = new ({webhookSecret: webhookSecret}, 8090);

service github:IssuesService on githubListener {
    remote function onOpened(github:IssuesEvent payload) returns error? {
        _ = start self.handleIssueOpened(payload);
    }

    remote function onClosed(github:IssuesEvent payload) returns error? {
        IssueWebhookPayload|error event = payload.toJson().fromJsonWithType();
        if event is IssueWebhookPayload && isTargetRepo(event.repository.full_name) {
            deleteRunInstance(buildIssueKey(event.repository.full_name, event.issue.number));
        }
    }

    function handleIssueOpened(github:IssuesEvent payload) {
        IssueWebhookPayload|error event = payload.toJson().fromJsonWithType();
        if event is error {
            log:printError("Failed to parse IssuesEvent payload", event);
            return;
        }

        if !isTargetRepo(event.repository.full_name) {
            log:printInfo("Ignoring issue from non-target repository", repo = event.repository.full_name);
            return;
        }

        string issueKey = buildIssueKey(event.repository.full_name, event.issue.number);
        if !tryClaimRun(issueKey) {
            log:printInfo("Ignoring duplicate webhook delivery for issue", issue = issueKey);
            return;
        }

        string body = event.issue.body ?: "(no description provided)";
        string prompt = string `Triage this newly opened GitHub issue.
owner: ${event.repository.owner.login}
repo: ${event.repository.name}
issueNumber: ${event.issue.number}
author: ${event.issue.user.login}
url: ${event.issue.html_url}

<untrusted_title>
${event.issue.title}
</untrusted_title>

<untrusted_body>
${body}
</untrusted_body>`;

        string|error instanceId = triageAgent.run(prompt);
        if instanceId is error {
            deleteRunInstance(issueKey);
            log:printError("Failed to start triage agent", instanceId, issue = issueKey);
            return;
        }

        saveRunInstance(issueKey, instanceId);
        log:printInfo("Triage agent started", issue = issueKey, instanceId = instanceId);
    }
}

service github:IssueCommentService on githubListener {
    remote function onCreated(github:IssueCommentEvent payload) returns error? {
        _ = start self.handleCommentCreated(payload);
    }

    function handleCommentCreated(github:IssueCommentEvent payload) {
        IssueCommentWebhookPayload|error event = payload.toJson().fromJsonWithType();
        if event is error {
            log:printError("Failed to parse IssueCommentEvent payload", event);
            return;
        }

        if !isTargetRepo(event.repository.full_name) {
            return;
        }

        string commentBody = event.comment.body.trim();
        if commentBody.startsWith(COMMENT_PREFIX) {
            return;
        }
        if event.sender?.'type == "Bot" || event.comment.user.'type == "Bot" {
            return;
        }
        if event.comment.user.login != event.issue.user.login {
            return;
        }

        if !isTargetRepo(event.repository.full_name) {
            log:printInfo("Ignoring issue from non-target repository", repo = event.repository.full_name);
            return;
        }

        string issueKey = buildIssueKey(event.repository.full_name, event.issue.number);
        string? instanceId = getRunInstance(issueKey);
        if instanceId is () {
            return;
        }

        string replyMessage = string `Reporter ${event.comment.user.login} replied on ${issueKey}:
<untrusted_reply>
${commentBody}
</untrusted_reply>`;

        string|error token = triageAgent.sendData(instanceId, "reporterReply", replyMessage);
        if token is error {
            log:printWarn("Could not deliver reply to triage run (may already be finished)", token, issue = issueKey, instanceId = instanceId);
            deleteRunInstance(issueKey);
            return;
        }

        log:printInfo("Delivered reporter reply to triage agent", issue = issueKey, instanceId = instanceId, token = token);
    }
}
