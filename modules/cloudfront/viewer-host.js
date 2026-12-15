// CloudFront Function (viewer request). The ALB origin always receives Host: origin.<domain>,
// so copy the host the viewer used (<domain>, staff.<domain> or auth.<domain>) into a header the KSYS gateway
// can route on. Also pass the viewer's real IP address: Kong rate-limits per client on
// x-ksys-client-ip (X-Forwarded-For can be faked by the client). Any value a client sends in
// these headers is overwritten.
function handler(event) {
  var request = event.request;
  var host = request.headers.host ? request.headers.host.value : '';
  request.headers['x-ksys-viewer-host'] = { value: host };
  request.headers['x-ksys-client-ip'] = { value: event.viewer.ip };
  return request;
}
