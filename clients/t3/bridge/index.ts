import type { Backend } from './backend'
import { routeT3Request } from './rewrites'
import { startBridge } from './server'

export const t3Client = { client: 'T3', route: routeT3Request } as const

export const startT3Bridge = (options: {
	/** The password T3 generated for the server it believes it spawned. */
	readonly password: string
	readonly backend: () => Promise<Backend>
	readonly hostname?: string
	readonly port?: number
}) => startBridge({ ...t3Client, ...options })
