import { spawnSync } from 'node:child_process'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

export function prepareService(opencode, hostname, port, environment = process.env) {
	function service(...args) {
		const result = spawnSync(opencode, ['service', ...args], {
			env: environment,
			encoding: 'utf8',
			stdio: ['ignore', 'pipe', 'inherit'],
		})
		if (result.error) throw result.error
		if (result.status !== 0) {
			throw new Error(`OpenCode service ${args[0]} failed (${result.signal ?? result.status})`)
		}
		return result.stdout.trimEnd()
	}

	for (const [key, value] of [
		['hostname', hostname],
		['port', String(port)],
	]) {
		if (service('get', key) !== value) service('set', key, value)
	}
	// A compatible incumbent makes serve exit successfully instead of being supervised.
	service('stop')
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
	const [opencode, hostname, port] = process.argv.slice(2)
	if (!opencode || !hostname || !port) {
		throw new Error('Usage: opencode-service.mjs <opencode> <hostname> <port>')
	}
	prepareService(opencode, hostname, port)
	// Native service mode resolves discovery paths before applying the saved environment.
	process.execve(opencode, [opencode, 'serve', '--service', '--hostname', hostname, '--port', port])
}
