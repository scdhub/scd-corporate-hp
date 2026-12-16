// CloudFront Functions (cloudfront-js-2.0) / viewer-request
// - /about/      → /about/index.html を S3 から取得する
// - /about       → /about/ へ 301 リダイレクト（相対パスのリンクが壊れないようにする）
// - /style.css 等の拡張子付きのパスはそのまま
function handler(event) {
  var request = event.request;
  var uri = request.uri;

  if (uri.endsWith('/')) {
    request.uri = uri + 'index.html';
    return request;
  }

  var lastSegment = uri.substring(uri.lastIndexOf('/') + 1);
  if (lastSegment.indexOf('.') === -1) {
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
