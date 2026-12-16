// CloudFront Functions (cloudfront-js-2.0) / viewer-request
// - /about/      → /about/index.html を S3 から取得する
// - /about       → /about/ へ 301 リダイレクト（相対パスのリンクが壊れないようにする）
// - /style.css 等の拡張子付きのパスはそのまま
//
// リダイレクトはサイト内のパスとして安全な形のときだけ行う。
// 「//evil.example」や「/\evil.example」のような URI をそのまま Location に入れると、
// ブラウザが外部ホストへの転送と解釈するおそれがあるため（オープンリダイレクト対策）。
// 条件に合わない URI は転送せずにそのまま S3 へ渡す（存在しなければ 404 ページになる）。

// 1 つ以上のセグメントからなり、各セグメントが空でなく、
// URL の非予約文字（英数字 . _ ~ -）か %XX だけでできているパス。
var SAFE_REDIRECT_PATH = /^(\/([A-Za-z0-9._~-]|%[0-9A-Fa-f]{2})+)+$/;

function handler(event) {
  var request = event.request;
  var uri = request.uri;

  if (uri.endsWith('/')) {
    request.uri = uri + 'index.html';
    return request;
  }

  var lastSegment = uri.substring(uri.lastIndexOf('/') + 1);
  if (lastSegment.indexOf('.') === -1 && SAFE_REDIRECT_PATH.test(uri)) {
    return {
      statusCode: 301,
      statusDescription: 'Moved Permanently',
      headers: {
        location: { value: uri + '/' + buildQueryString(request.querystring) }
      }
    };
  }

  return request;
}

function buildQueryString(querystring) {
  var parts = [];
  for (var key in querystring) {
    var entry = querystring[key];
    if (entry.multiValue) {
      for (var i = 0; i < entry.multiValue.length; i++) {
        parts.push(key + '=' + entry.multiValue[i].value);
      }
    } else {
      parts.push(entry.value === '' ? key : key + '=' + entry.value);
    }
  }
  return parts.length > 0 ? '?' + parts.join('&') : '';
}
