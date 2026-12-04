import type { SessionRequest } from '@opencode/plugin/effect/session'
import { Effect } from 'effect'
import { expect, test } from 'vitest'
import { hasT3Context, injectT3Guidance, loadT3Guidance } from '../opencode-plugin/instructions'
import { T3_CONTEXT } from '../protocol'
import toolNames from './fixtures/t3-tool-names.json'

test('loads primary T3 guidance that names only tools primary agents keep', async () => {
	const guidance = await Effect.runPromise(loadT3Guidance())
	expect(guidance).toContain('## T3 Code integration')
	expect(toolNames.filter((name) => guidance.includes(`\`${name}\``))).toEqual(['request_secret'])
	expect(guidance).not.toContain("T3's browser tools")
})

test('replaces the marker in initial and chronological instructions without editing conversation content', () => {
	const request: Pick<SessionRequest, 'system' | 'messages'> = {
		system: [
			{ type: 'text', text: 'Unchanged agent instructions' },
			{ type: 'text', text: `<context key="t3-code">\n${T3_CONTEXT}\n</context>\nOther context` },
		],
		messages: [
			{ role: 'system', content: [{ type: 'text', text: `Updated context: ${T3_CONTEXT}` }] },
			{ role: 'user', content: [{ type: 'text', text: T3_CONTEXT }] },
			{ role: 'assistant', content: [{ type: 'text', text: T3_CONTEXT }] },
			{
				role: 'tool',
				content: [
					{
						type: 'tool-result',
						name: 'fixture',
						id: 'call_fixture',
						result: { type: 'text', value: T3_CONTEXT },
					},
				],
			},
		],
	}
	const conversation = structuredClone(request.messages.slice(1))
	expect(hasT3Context(request)).toBe(true)
	injectT3Guidance(request, '')
	expect(request.system[0]?.text).toBe('Unchanged agent instructions')
	expect(request.system[1]?.text).toBe('<context key="t3-code">\n\n</context>\nOther context')
	expect(request.messages[0]?.content).toEqual([{ type: 'text', text: 'Updated context: ' }])
	expect(request.messages.slice(1)).toEqual(conversation)
	expect(hasT3Context(request)).toBe(false)
})

test('ordinary sessions have no T3 marker to expand', () => {
	expect(
		hasT3Context({ system: [{ type: 'text', text: 'Ordinary OpenCode guidance' }], messages: [] }),
	).toBe(false)
	expect(
		hasT3Context({
			system: [],
			messages: [{ role: 'user', content: [{ type: 'text', text: T3_CONTEXT }] }],
		}),
	).toBe(false)
})

test('a native child receives no injected guidance without a marker', () => {
	const request: Pick<SessionRequest, 'system' | 'messages'> = {
		system: [{ type: 'text', text: 'Original research instructions' }],
		messages: [],
	}
	injectT3Guidance(request, '')
	injectT3Guidance(request, '')
	expect(request.system).toEqual([{ type: 'text', text: 'Original research instructions' }])
})
