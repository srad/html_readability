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

const blockElements = {
  'blockquote',
  'dl',
  'div',
  'img',
  'ol',
  'p',
  'pre',
  'table',
  'ul',
  'section',
  'figure',
  'header',
  'footer',
  'nav',
  'aside',
  'details',
  'main',
  'article',
  'form',
  'fieldset',
  'address',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'hr',
};

const removableTags = {
  'form',
  'fieldset',
  'object',
  'embed',
  'footer',
  'aside',
  'link',
  'iframe',
  'input',
  'textarea',
  'select',
  'button',
};
