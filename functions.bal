import ballerina/http;
import ballerina/log;
import ballerina/mime;
import ballerina/url;
import ballerina/workflow;

# Search open GitHub issues in the same repository to check for duplicates.
# + owner - Repository owner login
# + repo - Repository name
# + query - Short keywords describing the issue
# + excludeIssueNumber - Current issue number to exclude from results
# + return - JSON array of matching open issues (number, title, url), or "[]"
@workflow:Activity
isolated function searchIssues(string owner, string repo, string query, int excludeIssueNumber) returns string|error {
    check ensureTargetRepo(owner, repo);
    string searchExpr = string `${query} repo:${owner}/${repo} is:issue is:open`;
    string encodedQuery = check url:encode(searchExpr, "UTF-8");
    http:Response res = check githubClient->get(string `/search/issues?q=${encodedQuery}&per_page=10`, GITHUB_HEADERS);
    check checkOk(res, "GitHub searchIssues");

    json payload = check res.getJsonPayload();
    GitHubSearchResponse searchRes = check payload.fromJsonWithType();

    json[] matches = [];
    foreach GitHubSearchItem item in searchRes.items {
        if item.number != excludeIssueNumber {
            matches.push({number: item.number, title: item.title, url: item.html_url});
        }
    }
    return matches.toJsonString();
}

# Add or remove allowed labels on a GitHub issue, and optionally close it as a duplicate.
# + owner - Repository owner login
# + repo - Repository name
# + issueNumber - Issue number
# + addLabels - Labels to add (allowed: bug, enhancement, question, needs-info, critical, duplicate)
# + removeLabels - Labels to remove
# + closeAsDuplicate - Set true ONLY to close a confirmed duplicate as not_planned
# + return - Confirmation message or error
@workflow:Activity
isolated function updateIssue(
        string owner,
        string repo,
        int issueNumber,
        string[] addLabels = [],
        string[] removeLabels = [],
        boolean closeAsDuplicate = false
) returns string|error {
    check ensureTargetRepo(owner, repo);
    string[] toAdd = [];
    foreach string label in addLabels {
        if ALLOWED_LABELS.indexOf(label) == () {
            return error(string `Disallowed label: ${label}`);
        }
        if toAdd.indexOf(label) == () {
            toAdd.push(label);
        }
    }
    if closeAsDuplicate && toAdd.indexOf("duplicate") == () {
        toAdd.push("duplicate");
    }

    foreach string label in removeLabels {
        if ALLOWED_LABELS.indexOf(label) == () {
            return error(string `Disallowed label: ${label}`);
        }
    }

    if toAdd.length() > 0 {
        string addPath = string `/repos/${owner}/${repo}/issues/${issueNumber}/labels`;
        http:Response res = check githubClient->post(addPath, <json>{labels: toAdd}, GITHUB_HEADERS);
        check checkOk(res, "GitHub addLabels");
    }

    foreach string label in removeLabels {
        string encodedLabel = check url:encode(label, "UTF-8");
        string delPath = string `/repos/${owner}/${repo}/issues/${issueNumber}/labels/${encodedLabel}`;
        http:Response res = check githubClient->delete(delPath, headers = GITHUB_HEADERS);
        if res.statusCode != 404 {
            check checkOk(res, string `GitHub removeLabel(${label})`);
        }
    }

    if closeAsDuplicate {
        string patchPath = string `/repos/${owner}/${repo}/issues/${issueNumber}`;
        json body = {state: "closed", state_reason: "not_planned"};
        http:Response res = check githubClient->patch(patchPath, body, GITHUB_HEADERS);
        check checkOk(res, "GitHub closeAsDuplicate");
    }

    return "updated";
}

# Post a comment on a GitHub issue. Automatically prefixes with "[TriageTalk]".
# + owner - Repository owner login
# + repo - Repository name
# + issueNumber - Issue number
# + body - Comment text (under 120 words, friendly and neutral)
# + return - "commented" on success, or an error
@workflow:Activity
isolated function commentOnIssue(string owner, string repo, int issueNumber, string body) returns string|error {
    check ensureTargetRepo(owner, repo);
    string trimmed = body.trim();
    string finalBody = trimmed.startsWith(COMMENT_PREFIX) ? trimmed : string `${COMMENT_PREFIX} ${trimmed}`;
    string path = string `/repos/${owner}/${repo}/issues/${issueNumber}/comments`;
    http:Response res = check githubClient->post(path, <json>{body: finalBody}, GITHUB_HEADERS);
    check checkOk(res, "GitHub commentOnIssue");
    return "commented";
}

# Send a short text alert to the maintainer on Telegram. Use for normal severity issues.
# + message - One-line plain-text summary
# + return - "sent" on success, or an error
@workflow:Activity
isolated function sendTelegramText(string message) returns string|error {
    string path = string `/bot${telegramBotToken}/sendMessage`;
    http:Response res = check telegramClient->post(path, <json>{chat_id: telegramChatId, text: message});
    check checkOk(res, "Telegram sendMessage");
    return "sent";
}

# Send a short spoken voice briefing to the maintainer on Telegram for urgent issues.
# Falls back to a text alert if voice synthesis or upload fails.
# + script - Plain-word spoken script (at most 500 characters, no URLs or code)
# + return - "sent_voice" or "sent_text_fallback" on success, or an error
@workflow:Activity
isolated function sendVoiceBriefing(string script) returns string|error {
    string trimmed = script.trim();
    if trimmed.length() > MAX_VOICE_SCRIPT_LENGTH {
        trimmed = trimmed.substring(0, MAX_VOICE_SCRIPT_LENGTH);
    }

    error? voiceErr = sendVoiceViaTelegram(trimmed);
    if voiceErr is error {
        log:printWarn("Voice briefing failed; falling back to Telegram text", voiceErr);
        _ = check sendTelegramText(string `[URGENT] ${trimmed}`);
        return "sent_text_fallback";
    }
    return "sent_voice";
}

isolated function sendVoiceViaTelegram(string script) returns error? {
    json ttsBody = {
        text: script,
        model_id: "eleven_multilingual_v2"
    };
    map<string> headers = {
        "xi-api-key": elevenlabsApiKey,
        "Accept": "audio/ogg"
    };
    string ttsPath = string `/v1/text-to-speech/${elevenlabsVoiceId.trim()}?output_format=opus_48000_64`;
    http:Response ttsRes = check elevenlabsClient->post(ttsPath, ttsBody, headers);
    check checkOk(ttsRes, "ElevenLabs TTS");
    byte[] audioBytes = check ttsRes.getBinaryPayload();

    mime:ContentDisposition chatDisposition = new;
    chatDisposition.disposition = "form-data";
    chatDisposition.name = "chat_id";
    mime:Entity chatIdPart = new;
    chatIdPart.setContentDisposition(chatDisposition);
    chatIdPart.setText(telegramChatId);

    mime:ContentDisposition voiceDisposition = new;
    voiceDisposition.disposition = "form-data";
    voiceDisposition.name = "voice";
    voiceDisposition.fileName = "briefing.ogg";
    mime:Entity voicePart = new;
    voicePart.setContentDisposition(voiceDisposition);
    voicePart.setByteArray(audioBytes, "audio/ogg");

    http:Request req = new;
    req.setBodyParts([chatIdPart, voicePart], contentType = mime:MULTIPART_FORM_DATA);
    http:Response tgRes = check telegramClient->post(string `/bot${telegramBotToken}/sendVoice`, req);
    check checkOk(tgRes, "Telegram sendVoice");
}

isolated function ensureTargetRepo(string owner, string repo) returns error? {
    string fullName = string `${owner}/${repo}`;
    if !isTargetRepo(fullName) {
        return error(string `Repository ${fullName} is not allowed (configured targetRepo: ${targetRepo})`);
    }
}

isolated function checkOk(http:Response res, string context) returns error? {
    if res.statusCode < 200 || res.statusCode >= 300 {
        string|error body = res.getTextPayload();
        string detail = body is string ? body : "(unreadable body)";
        return error(string `${context} failed with HTTP ${res.statusCode}: ${detail}`);
    }
}
