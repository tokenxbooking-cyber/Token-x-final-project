// Edge Function: razorpay-create-order
// Creates a verified Razorpay Order for Token-X customer bookings (Rs 20)
// and provider annual subscriptions (Rs 99/yr) using server-side secrets.
//
// Required Edge Secrets:
//   RAZORPAY_KEY_ID      = rzp_live_... (or rzp_test_...)
//   RAZORPAY_KEY_SECRET  = <secret from Razorpay Dashboard>
// Optional:
//   RAZORPAY_MERCHANT_NAME = Token-X

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const FIXED_PAISE_AMOUNTS: Record<string, number> = {
  booking_token: 2000, // Rs 20.00 customer booking token fee
  provider_subscription: 9900, // Rs 99.00/yr provider annual membership
};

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

  const keyId = (Deno.env.get('RAZORPAY_KEY_ID') ?? '').trim();
  const keySecret = (Deno.env.get('RAZORPAY_KEY_SECRET') ?? '').trim();
  const merchantName = (Deno.env.get('RAZORPAY_MERCHANT_NAME') ?? 'Token-X').trim() || 'Token-X';

  if (!keyId || !keySecret) {
    return Response.json(
      {
        error: 'Razorpay gateway credentials are not configured on the server yet.',
        code: 'RAZORPAY_NOT_CONFIGURED',
      },
      { status: 503, headers: corsHeaders },
    );
  }

  try {
    const body = await req.json() as {
      payment_type?: string;
      receipt?: string;
      service_name?: string;
      provider_id?: string;
      user_id?: string;
    };

    const paymentType = (body.payment_type ?? '').trim();
    const amountPaise = FIXED_PAISE_AMOUNTS[paymentType];
    if (!amountPaise) {
      return Response.json(
        { error: 'Unsupported payment_type. Expected booking_token or provider_subscription.' },
        { status: 400, headers: corsHeaders },
      );
    }

    const rawReceipt = (body.receipt ?? `tkx_${Date.now()}`).replace(/[^A-Za-z0-9_-]/g, '');
    const receipt = rawReceipt.slice(0, 40) || `tkx_${Date.now()}`;

    const credentials = btoa(`${keyId}:${keySecret}`);
    const orderRes = await fetch('https://api.razorpay.com/v1/orders', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Basic ${credentials}`,
      },
      body: JSON.stringify({
        amount: amountPaise,
        currency: 'INR',
        receipt,
        notes: {
          merchant_name: merchantName,
          payment_type: paymentType,
          service_name: (body.service_name ?? '').slice(0, 80),
          provider_id: (body.provider_id ?? '').slice(0, 64),
          user_id: (body.user_id ?? '').slice(0, 64),
        },
      }),
    });

    const orderJson = await orderRes.json() as Record<string, unknown>;
    if (!orderRes.ok) {
      return Response.json(
        { error: 'Unable to initiate Razorpay payment order right now.' },
        { status: 502, headers: corsHeaders },
      );
    }

    return Response.json(
      {
        order_id: orderJson.id,
        amount: orderJson.amount ?? amountPaise,
        currency: orderJson.currency ?? 'INR',
        key_id: keyId,
        merchant_name: merchantName,
      },
      { status: 200, headers: corsHeaders },
    );
  } catch {
    return Response.json(
      { error: 'Invalid payment order request.' },
      { status: 400, headers: corsHeaders },
    );
  }
}

Deno.serve(handler);
