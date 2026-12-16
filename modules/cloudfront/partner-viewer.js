// CloudFront Function (viewer request) of the partner distribution (partners.<domain>).
// By the time it runs, CloudFront has already checked the client certificate against the partner
// CA trust store (viewer mTLS, mode required) and added the CloudFront-Viewer-Cert-* headers.
// It passes to Kong:
//   x-ksys-viewer-host          partners.<domain> (Kong's partner routes match on it)
//   x-ksys-client-ip            the partner's IP address
//   x-ksys-client-cert-sha256   the certificate's SHA-256 fingerprint, lower case, no colons;
//                               Kong maps it to one partner (revoked = no longer in that list)
// Any value a client sends in these headers is overwritten or removed.
function handler(event) {
  var request = event.request;
  var headers = request.headers;
  var host = headers.host ? headers.host.value : '';
  var sha = headers['cloudfront-viewer-cert-sha256'];

  headers['x-ksys-viewer-host'] = { value: host };
  headers['x-ksys-client-ip'] = { value: event.viewer.ip };
  if (sha && sha.value) {
    headers['x-ksys-client-cert-sha256'] = { value: sha.value.toLowerCase().replace(/:/g, '') };
  } else {
    delete headers['x-ksys-client-cert-sha256'];
  }
  return request;
}
