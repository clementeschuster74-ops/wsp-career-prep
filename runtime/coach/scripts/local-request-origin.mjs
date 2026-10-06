import { BlockList, isIP } from "node:net";

const LOOPBACK_IPV6 = new BlockList();
LOOPBACK_IPV6.addAddress("::1", "ipv6");
LOOPBACK_IPV6.addSubnet("::ffff:127.0.0.0", 104, "ipv6");

function isLoopbackAddress(value) {
  if (typeof value !== "string") return false;
  if (isIP(value) === 4) return value.split(".")[0] === "127";
  return isIP(value) === 6 && LOOPBACK_IPV6.check(value, "ipv6");
}

function parseLoopbackHost(value) {
  if (typeof value !== "string" || value === "" || /[,\s\0-\x1f\x7f@]/.test(value)) return null;
  const bracketed = /^\[([^\]]+)\](?::(\d{1,5}))?$/.exec(value);
  const unbracketed = /^([^:]+)(?::(\d{1,5}))?$/.exec(value);
  const match = bracketed ?? unbracketed;
  if (match === null || isIP(match[1]) !== (bracketed ? 6 : 4) || !isLoopbackAddress(match[1])) return null;
  if (match[2] !== undefined && Number(match[2]) > 65_535) return null;
  return value;
}

export function trustedLoopbackOrigin(request) {
  const hostFields = Array.isArray(request.rawHeaders)
    ? request.rawHeaders.filter((value, index) => index % 2 === 0 && value.toLowerCase() === "host")
    : [];
  if (hostFields.length !== 1) return null;
  const host = parseLoopbackHost(request.headers.host);
  if (!isLoopbackAddress(request.socket?.remoteAddress) || host === null) return null;
  return `${request.socket?.encrypted === true ? "https" : "http"}://${host}`;
}

// A matching Origin is trustworthy only after validating the credentialed listener's Host.
export function browserMetadataAllowed(request, requireLoopback = false) {
  const trustedOrigin = requireLoopback ? trustedLoopbackOrigin(request) : null;
  if (requireLoopback && trustedOrigin === null) return false;
  const fetchSite = request.headers["sec-fetch-site"];
  const allowedSites = requireLoopback ? ["same-origin", "none"] : ["same-origin", "same-site", "none"];
  if (fetchSite !== undefined && (typeof fetchSite !== "string" || !allowedSites.includes(fetchSite))) return false;
  const origin = request.headers.origin;
  if (origin === undefined) return true;
  const host = request.headers.host;
  if (typeof origin !== "string" || typeof host !== "string") return false;
  if (requireLoopback) return origin === trustedOrigin;
  try {
    const protocol = request.socket?.encrypted ? "https" : "http";
    return new URL(origin).origin === new URL(`${protocol}://${host}`).origin;
  } catch {
    return false;
  }
}
