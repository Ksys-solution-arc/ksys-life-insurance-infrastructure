// CloudFront Function (viewer request) of the partner distribution (partners.<domain>).
// By the time it runs, CloudFront has already checked the client certificate against the partner
// CA trust store (viewer mTLS, mode required). It passes to Kong:
//   x-ksys-viewer-host          partners.<domain> (Kong's partner routes match on it)
//   x-ksys-client-ip            the partner's IP address
//   x-ksys-client-cert-sha256   the certificate's SHA-256 fingerprint; Kong maps it to one partner
//                               (revoked = no longer in that list)
//   x-ksys-client-cert-validity the certificate's dates (NotBefore=...;NotAfter=...); Kong's
//                               ksys-cert-expiry plugin warns the partner before it expires
// The certificate headers are CloudFront's own CloudFront-Viewer-Cert-Sha256 and -Validity,
// renamed with the cf.mtls helper. The CloudFront-Viewer-Cert-* headers are not in event.request.headers, and the
// origin request policy (AllViewerExceptHostHeader) does not forward them, so the helper is what
// makes CloudFront send them to the origin.
// Any value a client sends in these headers is overwritten or removed.
import cf from 'cloudfront';

function handler(event) {
  var request = event.request;
  var headers = request.headers;
  var host = headers.host ? headers.host.value : '';

  headers['x-ksys-viewer-host'] = { value: host };
  headers['x-ksys-client-ip'] = { value: event.viewer.ip };
  delete headers['x-ksys-client-cert-sha256'];
  delete headers['x-ksys-client-cert-validity'];

  cf.mtls.renameClientCertHeaders({
    'CloudFront-Viewer-Cert-Sha256': 'X-Ksys-Client-Cert-Sha256',
    'CloudFront-Viewer-Cert-Validity': 'X-Ksys-Client-Cert-Validity',
  });
  return request;
}
