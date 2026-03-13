import { createClient } from "@supabase/supabase-js";

// ---------------------------------------------------------------------------
// Browser client — uses the public anon key, safe for client components.
// RLS policies enforce per-user access.
// ---------------------------------------------------------------------------
export const supabaseBrowser = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL!,
  process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!
);

// ---------------------------------------------------------------------------
// Server / admin client — uses the service-role key, bypasses RLS.
// ⚠️  NEVER import this in client components or expose to the browser.
// ---------------------------------------------------------------------------
export const supabaseAdmin = createClient(
  process.env.SUPABASE_URL!,
  process.env.SUPABASE_SERVICE_ROLE_KEY!
);
