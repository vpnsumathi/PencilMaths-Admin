import type { NextConfig } from 'next';

// Security headers on every page and file (audit R6, guide 32).
// - No other website may show the portal inside its own page (stops "click-jacking").
// - Links to other sites send only "ukpmadmin.com", never the page address (hand-in links carry a code).
// - The browser must not guess file types. Only the app itself may use the camera (the hand-in "Take photo"
//   button); no page may use the microphone or location.
// - The content rules (Content-Security-Policy) are in "report only" mode: nothing is blocked; a page that would
//   break shows a warning in the browser console. Check Staging's console for a while before enforcing them.
const reportOnlyPolicy = [
  "default-src 'self'",
  "script-src 'self' 'unsafe-inline'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob: https:",
  "font-src 'self' data:",
  "connect-src 'self' https://*.supabase.co wss://*.supabase.co",
  "worker-src 'self' blob:",
  "frame-src 'none'",
  "object-src 'none'",
  "base-uri 'self'",
  "form-action 'self'",
].join('; ');

const securityHeaders = [
  { key: 'Content-Security-Policy', value: "frame-ancestors 'none'" },
  { key: 'X-Frame-Options', value: 'DENY' },
  { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
  { key: 'X-Content-Type-Options', value: 'nosniff' },
  { key: 'Permissions-Policy', value: 'camera=(self), microphone=(), geolocation=(), payment=(), usb=()' },
  { key: 'Content-Security-Policy-Report-Only', value: reportOnlyPolicy },
];

const nextConfig: NextConfig = {
  // Homework photos are sent one at a time (shrunk on the phone); allow up to 5 MB each.
  experimental: { serverActions: { bodySizeLimit: '5mb' } },
  async headers() {
    return [{ source: '/:path*', headers: securityHeaders }];
  },
};

export default nextConfig;
