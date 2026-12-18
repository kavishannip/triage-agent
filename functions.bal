import ballerina/http;

# Send a short text alert to the maintainer on Telegram. Use for normal severity issues.
# + return - "sent" on success, or an error
function sendTelegramText(string message) returns string|error {
    http:Response res = check httpClient->post("\"/bot\" + telegramBotToken + \"/sendMessage\"", <json>{chat_id: telegramChatId, text: message});
}
