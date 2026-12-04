import { readdirSync, readFileSync } from 'node:fs'
import type { Permission } from '@opencode/schema/permission'
import { describe, expect, test } from 'vitest'
import {
	hasT3Permissions,
	isT3SupportAgent,
	normalizeT3Permissions,
	ownT3Namespace,
	samePermissionRules,
} from '../opencode-plugin/permissions'
import { canonicalT3Namespace } from '../protocol'
import toolNames from './fixtures/t3-tool-names.json'

const supportAgents = ['research', 'oracle', 'worker']
const isolatedAgents = [...supportAgents, 'review-design', 'review-verifier']
test('every packaged support agent receives T3 isolation', () => {
	const directory = new URL('../../../opencode/agents/', import.meta.url)
	const packagedSupportAgents = readdirSync(directory)
		.filter((file) => file.endsWith('.md'))
		.filter((file) => {
			const contents = readFileSync(new URL(file, directory), 'utf8')
			const frontmatter = /^---\r?\n([\s\S]*?)\r?\n---/.exec(contents)?.[1] ?? ''
			return /^mode: subagent$/m.test(frontmatter) && !/^disabled: true$/m.test(frontmatter)
		})
		.map((file) => file.slice(0, -3))
	expect(packagedSupportAgents.sort()).toEqual([...supportAgents].sort())
	for (const agent of packagedSupportAgents) expect(isT3SupportAgent(agent)).toBe(true)
	expect(isT3SupportAgent('limitless')).toBe(false)
	expect(isT3SupportAgent('review')).toBe(false)
})
const namespaces = [
	't3-code-35ce915b-46a3-4496-9544-eaf1261c948d',
	't3-code-thread_x',
	't3-code-_x',
	't3-code-0123456789abcdef',
]
const nativeDefaults: Permission.Ruleset = [{ action: '*', resource: '*', effect: 'allow' }]

function t3Rules(namespace: string): Permission.Rule[] {
	return [
		{ action: '*', resource: '*', effect: 'allow' },
		{ action: 't3-code-*', resource: '*', effect: 'deny' },
		{ action: `${namespace}_*`, resource: '*', effect: 'allow' },
	]
}

const primaryTools = [
	'link_pull_request',
	'link_pull_requests',
	'list_thread_pull_requests',
	'request_secret',
	'unlink_pull_request',
	'unlink_pull_requests',
	'unwatch_pull_request',
	'watch_pull_request',
]

const delegationAndHtmlTools = [
	'delegate_task',
	'task_status',
	'task_cancel',
	'html_preview',
	'html_render',
]
// The deny lists that earlier releases persisted as each session's managed suffix.
const retiredDisabledTools = {
	'before T3 browser tools were disabled': delegationAndHtmlTools,
	'with T3 browser tools disabled': [...delegationAndHtmlTools, 'preview_*', 't3_preview_*'],
}

function retiredPolicy(namespace: string, support: boolean, disabled: string[]): Permission.Rule[] {
	const deny = (action: string): Permission.Rule => ({ action, resource: '*', effect: 'deny' })
	return [
		deny('t3-code-*'),
		{ action: `${namespace}_*`, resource: '*', effect: 'allow' },
		...(support ? [deny(`${namespace}_*`), deny('t3-code_*')] : []),
		...disabled.flatMap((name) => [deny(`t3-code_${name}`), deny(`${namespace}_${name}`)]),
	]
}

function matches(pattern: string, value: string): boolean {
	const expression = pattern
		.replace(/[.+^${}()|[\]\\]/g, '\\$&')
		.replaceAll('*', '.*')
		.replaceAll('?', '.')
	return new RegExp(`^${expression}$`).test(value)
}

function effectFor(rules: Permission.Ruleset, action: string, resource = '*') {
	return (
		[...rules]
			.reverse()
			.find((entry) => matches(entry.action, action) && matches(entry.resource, resource))
			?.effect ?? 'ask'
	)
}

describe.each(namespaces)('T3 session rules for %s', (sourceNamespace) => {
	const namespace = canonicalT3Namespace(sourceNamespace)
	test.each([
		'limitless',
		'review',
	])('allows %s only pull request linking and watching and secret requests', (agent) => {
		const rules = [...nativeDefaults, ...normalizeT3Permissions(t3Rules(sourceNamespace), agent)]
		expect(toolNames).toHaveLength(95)
		expect(
			toolNames.filter((name) => effectFor(rules, `${namespace}_${name}`) === 'allow'),
		).toEqual(primaryTools)
		// Tools from other T3 releases.
		for (const name of ['future_tool', 'preview_click', 'extra_request_secret']) {
			expect(effectFor(rules, `${namespace}_${name}`)).toBe('deny')
		}
		for (const name of [...toolNames, 'future_tool']) {
			expect(effectFor(rules, `t3-code_${name}`)).toBe('deny')
		}
	})

	test.each([
		'limitless',
		'review',
		...isolatedAgents,
	])('denies other T3 tools despite explicit grants for %s', (agent) => {
		const granted = ['html_preview', 'preview_open', 't3_thread_launch', 'future_tool']
		const rules = [
			...nativeDefaults,
			...normalizeT3Permissions(
				[
					...t3Rules(sourceNamespace),
					...['t3-code', sourceNamespace].flatMap((server) =>
						granted.map((name) => ({
							action: `${server}_${name}`,
							resource: '*',
							effect: 'allow' as const,
						})),
					),
				],
				agent,
			),
		]
		for (const server of ['t3-code', namespace]) {
			for (const name of granted) {
				expect(effectFor(rules, `${server}_${name}`)).toBe('deny')
			}
		}
	})

	test.each(isolatedAgents)('exposes no T3 tools to %s', (agent) => {
		const rules = [...nativeDefaults, ...normalizeT3Permissions(t3Rules(sourceNamespace), agent)]
		expect(
			toolNames.filter((name) => effectFor(rules, `${namespace}_${name}`) === 'allow'),
		).toEqual([])
		for (const name of [...toolNames, 'future_tool', 'preview_future_tool']) {
			expect(effectFor(rules, `t3-code-sibling_${name}`)).toBe('deny')
			expect(effectFor(rules, `t3-code_${name}`)).toBe('deny')
		}
		for (const name of ['future_tool', 'preview_future_tool', 'extra_preview_click']) {
			expect(effectFor(rules, `${namespace}_${name}`)).toBe('deny')
		}
	})

	test.each(
		isolatedAgents,
	)('overrides persisted browser grants for %s and stays idempotent', (agent) => {
		const legacy: Permission.Ruleset = [
			...t3Rules(sourceNamespace),
			{ action: `${sourceNamespace}_*`, resource: '*', effect: 'deny' },
			...['preview_open', 'preview_click', 'preview_snapshot', 't3_preview_list'].map((name) => ({
				action: `${sourceNamespace}_${name}`,
				resource: '*',
				effect: 'allow' as const,
			})),
			{ action: 't3-code_preview_open', resource: '*', effect: 'allow' },
		]
		const repaired = normalizeT3Permissions(legacy, agent)
		for (const name of [...toolNames, 'preview_future_tool']) {
			expect(effectFor(repaired, `${namespace}_${name}`)).toBe('deny')
			expect(effectFor(repaired, `t3-code_${name}`)).toBe('deny')
		}
		expect(normalizeT3Permissions(repaired, agent)).toEqual(repaired)
		const primary = normalizeT3Permissions(repaired, 'limitless')
		expect(effectFor(primary, `${namespace}_link_pull_request`)).toBe('allow')
		expect(effectFor(primary, `${namespace}_preview_open`)).toBe('deny')
		expect(normalizeT3Permissions(primary, agent)).toEqual(repaired)
	})

	test.each(
		Object.entries(retiredDisabledTools).flatMap(([era, disabled]) =>
			[
				['limitless', 'limitless'],
				['research', 'research'],
				['research', 'limitless'],
				['limitless', 'research'],
			].map(([savedAgent, agent]) => ({ era, disabled, savedAgent, agent })),
		),
	)('migrates a $savedAgent policy saved $era to a fresh $agent policy', ({
		disabled,
		savedAgent,
		agent,
	}) => {
		const grant: Permission.Rule = {
			action: 'read',
			resource: 'documents/*',
			effect: 'allow',
		}
		const saved = [
			{ action: 't3-code-*', resource: '*', effect: 'deny' as const },
			{ action: `${namespace}_*`, resource: '*', effect: 'allow' as const },
			grant,
			...retiredPolicy(namespace, isT3SupportAgent(savedAgent), disabled),
		]
		expect(normalizeT3Permissions(saved, agent)).toEqual(
			normalizeT3Permissions([...t3Rules(sourceNamespace), grant], agent),
		)
	})

	test('replaces an inherited primary or support policy without accumulating rules', () => {
		const primary = normalizeT3Permissions(t3Rules(sourceNamespace), 'limitless')
		const child = normalizeT3Permissions(primary, 'research')
		for (const agent of isolatedAgents) expect(normalizeT3Permissions(child, agent)).toEqual(child)
		expect(normalizeT3Permissions(child, 'limitless')).toEqual(primary)
		expect(ownT3Namespace(child)).toBe(namespace)
		expect(hasT3Permissions(child)).toBe(true)
	})
})

test('preserves operator asks, plan restrictions, grants, paths, and unrelated role restrictions', () => {
	const namespace = namespaces[0]
	if (namespace === undefined) throw new Error('Missing namespace fixture')
	const modeRules: Permission.Rule[] = [
		{ action: 'shell', resource: '*', effect: 'ask' },
		{ action: 'shell', resource: 'bun test', effect: 'allow' },
		{ action: 'edit', resource: '*', effect: 'deny' },
		{ action: 'edit', resource: '/plans/*', effect: 'allow' },
	]
	const input = [...modeRules, ...t3Rules(namespace)]
	const output = normalizeT3Permissions(input, 'research')
	const roleRules: Permission.Rule[] = [
		...nativeDefaults,
		{ action: 'question', resource: '*', effect: 'deny' },
		{ action: 'subagent', resource: '*', effect: 'deny' },
		{ action: 'notion_*', resource: '*', effect: 'deny' },
		{ action: 'notion_fetch', resource: '*', effect: 'allow' },
	]
	expect(output.slice(0, modeRules.length)).toEqual(modeRules)
	expect(input).toEqual([...modeRules, ...t3Rules(namespace)])
	const effective = [...roleRules, ...output]
	expect(effectFor(effective, 'shell', 'bun test')).toBe('allow')
	expect(effectFor(effective, 'shell', 'git status')).toBe('ask')
	expect(effectFor(effective, 'edit', '/plans/task.md')).toBe('allow')
	expect(effectFor(effective, 'edit', '/src/main.ts')).toBe('deny')
	expect(effectFor(effective, 'question')).toBe('deny')
	expect(effectFor(effective, 'subagent', 'research')).toBe('deny')
	expect(effectFor(effective, 'notion_fetch')).toBe('allow')
	expect(effectFor(effective, 'notion_write')).toBe('deny')
})

test('an unbound T3 session receives no T3 tools', () => {
	const rules = [...nativeDefaults, ...normalizeT3Permissions(nativeDefaults, 'limitless')]
	expect(effectFor(rules, 't3-code-sibling_preview_open')).toBe('deny')
	for (const name of toolNames) expect(effectFor(rules, `t3-code_${name}`)).toBe('deny')
	expect(effectFor(rules, 'shell')).toBe('allow')
	expect(ownT3Namespace(rules)).toBeUndefined()
})

test('prefix-related thread IDs become isolated namespaces', () => {
	const own = 't3-code-parent'
	const sibling = canonicalT3Namespace('t3-code-parent_child')
	const rules = [...nativeDefaults, ...normalizeT3Permissions(t3Rules(own), 'limitless')]
	expect(sibling.includes('_')).toBe(false)
	for (const name of toolNames) expect(effectFor(rules, `${sibling}_${name}`)).toBe('deny')
	expect(effectFor(rules, `${own}_request_secret`)).toBe('allow')
	expect(canonicalT3Namespace(sibling)).toBe(sibling)
})

test('rejects malformed or conflicting namespace anchors rather than guessing', () => {
	expect(() =>
		normalizeT3Permissions([...t3Rules('t3-code-one'), ...t3Rules('t3-code-two')], 'limitless'),
	).toThrow('Ambiguous')
	expect(() => normalizeT3Permissions(t3Rules('t3-code-bad/name'), 'limitless')).toThrow('Invalid')
	expect(() => normalizeT3Permissions(t3Rules(`t3-code-${'a'.repeat(57)}`), 'research')).toThrow(
		'Invalid',
	)
})

test('semantic equality ignores object key order but not rule order', () => {
	expect(
		samePermissionRules(
			[{ action: 'read', resource: '*', effect: 'allow' }],
			[{ effect: 'allow', resource: '*', action: 'read' }],
		),
	).toBe(true)
	expect(samePermissionRules(t3Rules('t3-code-one'), [...t3Rules('t3-code-one')].reverse())).toBe(
		false,
	)
})
