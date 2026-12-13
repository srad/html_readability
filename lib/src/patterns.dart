// Adapted for Dart from Mozilla Readability (ab4027a), Apache-2.0.
// Copyright (c) 2010 Arc90 Inc and 2010-2026 Mozilla and Contributors.
// See NOTICE and LICENSE-APACHE.

final unlikelyCandidates = RegExp(
  r'-ad-|ai2html|banner|breadcrumbs|combx|comment|community|cover-wrap|disqus|extra|footer|gdpr|header|legends|menu|related|remark|replies|rss|shoutbox|sidebar|skyscraper|social|sponsor|supplemental|ad-break|agegate|pagination|pager|popup|yom-remote',
  caseSensitive: false,
);

final okMaybeItsACandidate = RegExp(
  r'and|article|body|column|content|main|mathjax|shadow',
  caseSensitive: false,
);

final positive = RegExp(
  r'article|body|content|entry|hentry|h-entry|main|page|pagination|post|text|blog|story',
  caseSensitive: false,
);

final negative = RegExp(
  r'-ad-|hidden|^hid$| hid$| hid |^hid |banner|combx|comment|com-|contact|footer|gdpr|masthead|media|meta|outbrain|promo|related|scroll|share|shoutbox|sidebar|skyscraper|sponsor|shopping|tags|widget',
  caseSensitive: false,
);

final shareElements = RegExp(
  r'(\b|_)(share|sharedaddy)(\b|_)',
  caseSensitive: false,
);

final commas = RegExp(
  ',|،|﹐|︐|︑|⹁|⸴|⸲|，',
);

const blocks = {'blockquote', 'dl', 'div', 'img', 'ol', 'p', 'pre', 'table', 'ul'};
const phrasing = {
  'abbr', 'audio', 'b', 'bdo', 'br', 'button', 'cite', 'code', 'data',
  'datalist', 'dfn', 'em', 'embed', 'i', 'img', 'input', 'kbd', 'label',
  'mark', 'math', 'meter', 'noscript', 'object', 'output', 'progress', 'q',
  'ruby', 'samp', 'script', 'select', 'small', 'span', 'strong', 'sub', 'sup',
  'textarea', 'time', 'var', 'wbr',
};

final byline = RegExp(r'byline|author|dateline|writtenby|p-author', caseSensitive: false);
final videos = RegExp(
  r'//(www\.)?((dailymotion|youtube|youtube-nocookie|player\.vimeo|v\.qq|bilibili|live\.bilibili)\.com|(archive|upload\.wikimedia)\.org|player\.twitch\.tv)',
  caseSensitive: false,
);
final adOrLoading = RegExp(
  r'^(ad(vertising|vertisement)?|pub(licité)?|werb(ung)?|广告|Реклама|Anuncio|'
  r'(loading|正在加载|Загрузка|chargement|cargando)(…|\.\.\.)?)$',
  caseSensitive: false, unicode: true,
);
final articleTypes = RegExp(
  r'^Article|AdvertiserContentArticle|NewsArticle|AnalysisNewsArticle|AskPublicNewsArticle|'
  r'BackgroundNewsArticle|OpinionNewsArticle|ReportageNewsArticle|ReviewNewsArticle|Report|'
  r'SatiricalArticle|ScholarlyArticle|MedicalScholarlyArticle|SocialMediaPosting|BlogPosting|'
  r'LiveBlogPosting|DiscussionForumPosting|TechArticle|APIReference$',
);
