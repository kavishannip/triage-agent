type GitHubUser record {
    string login;
    string? 'type = ();
};

type GitHubRepository record {
    string full_name;
    string name;
    GitHubUser owner;
};

type GitHubIssue record {
    int number;
    string title;
    string? body = ();
    string html_url;
    GitHubUser user;
};

type GitHubComment record {
    string body;
    GitHubUser user;
};

type IssueWebhookPayload record {
    string action;
    GitHubRepository repository;
    GitHubIssue issue;
    GitHubUser? sender = ();
};

type IssueCommentWebhookPayload record {
    string action;
    GitHubRepository repository;
    GitHubIssue issue;
    GitHubComment comment;
    GitHubUser? sender = ();
};

type GitHubSearchItem record {
    int number;
    string title;
    string html_url;
};

type GitHubSearchResponse record {
    GitHubSearchItem[] items;
};
