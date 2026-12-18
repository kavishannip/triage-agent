# GitHub Personal Access Token (Issues: Read & Write, Metadata: Read-only, scoped to targetRepo)
configurable string githubToken = ?;
# Single GitHub repository this agent is allowed to triage, in "owner/repo" format
configurable string targetRepo = ?;
# Secret configured on the GitHub repository webhook
configurable string webhookSecret = ?;
# Telegram bot token from @BotFather
configurable string telegramBotToken = ?;
# Target Telegram chat ID for maintainer alerts
configurable string telegramChatId = ?;
# OpenAI API key for LLM reasoning
configurable string llmApiKey = ?;
# ElevenLabs API key for urgent voice briefings
configurable string elevenlabsApiKey = ?;
# ElevenLabs voice ID (defaults to "George"; override with any voice ID from your account)
configurable string elevenlabsVoiceId = "JBFqnCBsd6RMkjVDRZzb";
# Telegram Bot API base URL
configurable string telegramApiUrl = "https://api.telegram.org";

const string COMMENT_PREFIX = "[TriageTalk]";
const int MAX_VOICE_SCRIPT_LENGTH = 500;

final readonly & string[] ALLOWED_LABELS = [
    "bug",
    "enhancement",
    "question",
    "needs-info",
    "critical",
    "duplicate"
];

isolated function isTargetRepo(string repoFullName) returns boolean {
    return repoFullName.trim().toLowerAscii() == targetRepo.trim().toLowerAscii();
}
