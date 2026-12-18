import ballerina/crypto;
import ballerina/http;
import ballerina/log;

service /github on new http:Listener(8090) {
    resource function get health() returns http:Ok {
        return {body: {status: "ok"}};
    }

    resource function post webhook(http:Request req) returns http:Ok|http:Unauthorized|http:BadRequest {
        string|http:HeaderNotFoundError sigHeader = req.getHeader("X-Hub-Signature-256");
        string|http:HeaderNotFoundError eventHeader = req.getHeader("X-GitHub-Event");
        if sigHeader is error || eventHeader is error {
            return <http:Unauthorized>{body: {message: "Missing GitHub webhook headers"}};
        }

        byte[]|http:ClientError rawBody = req.getBinaryPayload();
        if rawBody is error {
            return <http:BadRequest>{body: {message: "Could not read request payload"}};
        }

        boolean|error validSig = verifyGitHubSignature(rawBody, sigHeader);
        if validSig is error || !validSig {
            log:printWarn("Rejected GitHub webhook with invalid signature");
            return <http:Unauthorized>{body: {message: "Invalid webhook signature"}};
        }

        if eventHeader == "ping" {
            log:printInfo("Received GitHub webhook ping");
            return <http:Ok>{body: {status: "pong"}};
        }

        string|error rawText = string:fromBytes(rawBody);
        if rawText is error {
            return <http:BadRequest>{body: {message: "Invalid UTF-8 payload"}};
        }
        json|error payloadJson = rawText.fromJsonString();
        if payloadJson is error {
            return <http:BadRequest>{body: {message: "Invalid JSON payload"}};
        }

        if eventHeader == "issues" {
            IssueWebhookPayload|error event = payloadJson.fromJsonWithType();
            if event is error {
                log:printError("Failed to parse issues webhook payload", event);
                return <http:BadRequest>{body: {message: "Invalid issues payload"}};
            }
            if event.action == "opened" {
                _ = start handleIssueOpened(event);
            } else if event.action == "closed" && isTargetRepo(event.repository.full_name) {
                deleteRunInstance(buildIssueKey(event.repository.full_name, event.issue.number));
            }
        } else if eventHeader == "issue_comment" {
            IssueCommentWebhookPayload|error event = payloadJson.fromJsonWithType();
            if event is error {
                log:printError("Failed to parse issue_comment webhook payload", event);
                return <http:BadRequest>{body: {message: "Invalid issue_comment payload"}};
            }
            if event.action == "created" {
                _ = start handleCommentCreated(event);
            }
        }

        return <http:Ok>{body: {status: "accepted"}};
    }
}

isolated function verifyGitHubSignature(byte[] rawBody, string providedHeader) returns boolean|error {
    byte[] mac = check crypto:hmacSha256(rawBody, webhookSecret.toBytes());
    string expected = "sha256=" + mac.toBase16().toLowerAscii();
    return constantTimeEquals(expected, providedHeader.trim());
}

isolated function constantTimeEquals(string a, string b) returns boolean {
    byte[] aBytes = a.toBytes();
    byte[] bBytes = b.toBytes();
    if aBytes.length() != bBytes.length() {
        return false;
    }
    int diff = 0;
    foreach int i in 0 ..< aBytes.length() {
        diff = diff | (aBytes[i] ^ bBytes[i]);
    }
    return diff == 0;
}

function handleIssueOpened(IssueWebhookPayload event) {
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

function handleCommentCreated(IssueCommentWebhookPayload event) {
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
