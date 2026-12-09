const youTubeEmbedReferer = 'https://gitlab.httpanimations.wfm';
const youTubeEmbedHeaders = <String, String>{'Referer': youTubeEmbedReferer};

String youTubeEmbedUrl(String videoId) =>
    'https://www.youtube-nocookie.com/embed/$videoId?rel=0';
