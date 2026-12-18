import ballerina/http;
import ballerinax/ai.openai;

configurable string llmApiKey = ?;

final openai:ModelProvider openaiModelprovider = check new ({
    apiKey: llmApiKey
}, "gpt-5.6-luna");
final http:Client httpClient = check new (httpClientUrl, timeout = 60);
