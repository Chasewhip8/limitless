import assert from 'node:assert/strict'
import { Host } from '@opencode/plugin/host'

const [limitless, t3Integration] = process.argv.slice(2)
assert(
	limitless && t3Integration,
	'Pass the built Limitless and T3 integration package directories',
)

// Build-host Bun can throw non-Error resolution failures for optional entrypoints.
// Use OpenCode's supported Node loader here.
for (const [id, directory] of [
	['limitless', limitless],
	['limitless.t3', t3Integration],
]) {
	const { server } = Host.resolve({ directory })
	assert(server, `Missing ${id} server entrypoint`)
	const { default: plugin } = await Host.load(server)
	assert.equal(plugin.id, id)
	assert.equal(typeof plugin.effect, 'function')
	console.log(`Validated ${id} server entrypoint in ${directory}`)
}
