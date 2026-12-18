import ballerina/http;
import ballerinax/ai.openai;

final readonly & map<string> GITHUB_HEADERS = {
    "Accept": "application/vnd.github+json",
    "X-GitHub-Api-Version": "2022-11-28"
};

final openai:ModelProvider openaiModelProvider = check new ({
    apiKey: llmApiKey
}, "gpt-5.6-luna");

final http:Client githubClient = check new ("https://api.github.com", {
    auth: {token: githubToken},
    timeout: 30
});

final http:Client telegramClient = check new (telegramApiUrl, {
    timeout: 60
});

final http:Client openaiClient = check new ("https://api.openai.com", {
    auth: {token: llmApiKey},
    timeout: 60
});
