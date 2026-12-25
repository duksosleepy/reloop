/**
 * Local development gateway.
 *
 * Reloop is one origin made of many services. In production an edge proxy
 * routes each path prefix to its service. Locally there is no proxy: this
 * app's dev server (`http://localhost:3000`) forwards those prefixes itself,
 * so the dashboard, docs, console and every API share one `localhost` origin
 * and its cookies. Paths are forwarded unchanged; WebSocket upgrades follow
 * the same routes.
 *
 * Development only. Keep in sync with the port table in
 * `apps/frontend/docs/content/docs/setup/port.mdx`.
 */

/** Path prefix (no trailing slash) to the local port that serves it. */
export const LOCAL_GATEWAY_ROUTES: ReadonlyArray<readonly [string, number]> = [
	// Frontends
	["/dashboard", 3001],
	["/console", 3002],
	["/docs", 3003],
	["/preferences", 3005],
	["/redirect", 3005],
	// APIs
	["/api/auth", 8000],
	["/api/domain", 8011],
	["/api/api-key", 8012],
	["/api/webhook", 8013],
	["/api/contacts", 8014],
	["/api/mail", 8015],
	["/api/logs", 8016],
	["/api/workflow", 8017],
	["/api/upload", 8018],
	["/api/template", 8019],
	["/api/email", 8022],
	["/api/credits", 8023],
	["/api/admin", 8024],
	["/api/tools", 8026],
	["/api/tool", 8026],
	["/api/campaigns", 8027],
	["/api/inbox", 8028],
	// MCP server and its OAuth protected-resource metadata
	["/mcp", 8029],
	["/.well-known/oauth-protected-resource", 8029],
	// OAuth authorization server discovery, served by auth
	["/.well-known/oauth-authorization-server", 8000],
	["/.well-known/openid-configuration", 8000],
];

export type GatewayRewrite = { source: string; destination: string };

/**
 * `beforeFiles` rewrites for the routes above; empty outside development.
 * `:path*` also matches the bare prefix, so `/dashboard` and
 * `/dashboard/login` both forward.
 */
export function localGatewayRewrites(
	nodeEnv: string | undefined = process.env.NODE_ENV,
): GatewayRewrite[] {
	if (nodeEnv !== "development") return [];
	return LOCAL_GATEWAY_ROUTES.map(([prefix, port]) => ({
		source: `${prefix}/:path*`,
		destination: `http://localhost:${port}${prefix}/:path*`,
	}));
}
