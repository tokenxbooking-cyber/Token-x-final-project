// Edge Function: razorpay-verify-payment
// Cryptographically verifies Razorpay checkout HMAC-SHA256 signatures
// before Token-X confirms a booking token or activates a provider plan.
//
// Required Edge Secret:
//   RAZORPAY_KEY_SECRET = <secret from Razorpay Dashboard>

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function toHex(buffer: ArrayBuffer): string {
  const bytes = new Uint8Array(buffer);
  let hex = '';
  for (let i = 0; i < bytes.length; i++) {
    hex += bytes[i].toString(16).padStart(2, '0');
  }
  return hex;
}

function timingSafeEquals(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const ab = enc.encode(a.toLowerCase());
  const bb = enc.encode(b.toLowerCase());
  if (ab.length !== bb.length) return false;
  let diff = 0;
  for (let i = 0; i < ab.length; i++) {
    diff |= ab[i] ^ bb[i];
  }
  return diff === 0;
}

export async function handler(req: Request): Promise<Response> {
  if (req.method === 'OPTIONS') {
    return new Response(null, { status: 204, headers: corsHeaders });
  }
  if (req.method !== 'POST') {
    return Response.json(
      { error: 'Method not allowed' },
      { status: 405, headers: corsHeaders },
    );
  }

  const keySecret = (Deno.env.get('RAZORPAY_KEY_SECRET') ?? '').trim();
  const merchantName = (Deno.env.get('RAZORPAY_MERCHANT_NAME') ?? 'Token-X').trim() || 'Token-X';
  if (!keySecret) {
    return Response.json(
      { verified: false, error: 'Razorpay verification secret not configured.' },
      { status: 503, headers: corsHeaders },
    );
  }

  try {
    const body = await req.json() as {
      razorpay_order_id?: string;
      razorpay_payment_id?: string;
      razorpay_signature?: string;
    };

    const orderId = (body.razorpay_order_id ?? '').trim();
    const paymentId = (body.razorpay_payment_id ?? '').trim();
    const signature = (body.razorpay_signature ?? '').trim();

    if (!orderId || !paymentId || !signature) {
      return Response.json(
        { verified: false, error: 'Missing payment verification details.' },
        { status: 400, headers: corsHeaders },
      );
    }

    const enc = new TextEncoder();
    const cryptoKey = await crypto.subtle.importKey(
      'raw',
      enc.encode(keySecret),
      { name: 'HMAC', hash: 'SHA-256' },
      false,
      ['sign'],
    );
    const mac = await crypto.subtle.sign(
      'HMAC',
      cryptoKey,
      enc.encode(`${orderId}|${paymentId}`),
    );
    const expectedSignature = toHex(mac);
    const verified = timingSafeEquals(expectedSignature, signature);

    return Response.json(
      {
        verified,
        order_id: orderId,
        payment_id: paymentId,
        merchant_name: merchantName,
        ...(verified ? {} : { error: 'Payment signature verification failed.' }),
      },
      { status: verified ? 200 : 400, headers: corsHeaders },
    );
  } catch {
    return Response.json(
      { verified: false, error: 'Invalid verification payload.' },
      { status: 400, headers: corsHeaders },
    );
  }
}

Deno.serve(handler);
