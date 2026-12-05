import { encode } from 'uqr'

/**
 * The QR code of the authenticator's otpauth URI (docs/plan/B8.md, story 2),
 * drawn here as SVG: the secret never leaves the page for an image service.
 * Error correction M; a quiet zone of four modules, as the standard asks.
 */
export function QrCode({ uri, label, size = 200 }: { uri: string; label: string; size?: number }) {
  const qr = encode(uri, { ecc: 'M', border: 4 })
  let path = ''
  qr.data.forEach((row, y) =>
    row.forEach((dark, x) => {
      if (dark) path += `M${x} ${y}h1v1h-1z`
    }),
  )
  return (
    <svg
      role="img"
      aria-label={label}
      data-uri={uri}
      width={size}
      height={size}
      viewBox={`0 0 ${qr.size} ${qr.size}`}
      shapeRendering="crispEdges"
      className="rounded-lg"
    >
      {/* Black on white, not the brand colours: every scanner reads it. */}
      <rect width={qr.size} height={qr.size} fill="#FFFFFF" />
      <path d={path} fill="#000000" />
    </svg>
  )
}
