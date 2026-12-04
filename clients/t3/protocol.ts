import { createHash } from 'node:crypto'

// The bridge persists a neutral marker. Native children inherit the permission
// binding, not the instruction entry.
export const T3_CONTEXT = '<!-- limitless:t3-context:v1 -->'

const namespacePattern = /^t3-code-[A-Za-z0-9_-]{1,56}$/

export function isT3Namespace(namespace: string): boolean {
	return namespacePattern.test(namespace)
}

export function canonicalT3Namespace(namespace: string): string {
	// An underscore is also OpenCode's server/tool separator. Hash only ambiguous
	// names so an own-server wildcard cannot grant another thread's tools.
	return namespace.startsWith('t3-code-') && namespace.includes('_')
		? `t3-code-${createHash('sha256').update(namespace).digest('hex').slice(0, 32)}`
		: namespace
}
