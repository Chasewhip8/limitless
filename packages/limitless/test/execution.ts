import { Agent } from '@opencode/schema/agent'
import { Session } from '@opencode/schema/session'
import { SessionMessage } from '@opencode/schema/session-message'
import { Tool } from '@opencode/schema/tool'
import { Effect, Schema } from 'effect'
import type { ToolExecutionContext } from '../core/execution'
import { makeToolExecutor } from '../plugin/tool-boundary'

export function testToolExecution(
	projectRoot: string,
	sessionId = 'session',
): ToolExecutionContext {
	return {
		projectRoot,
		sessionId,
		agent: 'limitless',
	}
}

export function testToolContext(execution: ToolExecutionContext): Tool.Context {
	return {
		sessionID: Session.ID.make(execution.sessionId),
		agent: Agent.ID.make(execution.agent),
		messageID: SessionMessage.ID.create(),
		id: Schema.decodeUnknownSync(Tool.CallID)('call_test'),
		progress: () => Effect.void,
		tool: { call: (name) => Effect.die(`Unexpected nested tool call: ${name}`) },
	}
}

export function testToolExecutor(execution: ToolExecutionContext) {
	return makeToolExecutor(() => Effect.succeed(execution.projectRoot))
}

export function settleTestTool(tool: Tool.Info, input: unknown, execution: ToolExecutionContext) {
	if (Schema.isSchema(tool.input))
		return tool.execute(Schema.decodeUnknownSync(tool.input)(input), testToolContext(execution))
	if ('~standard' in tool.input) {
		const standardInput = tool.input as Extract<Tool.ValueSchema, { readonly '~standard': unknown }>
		return Effect.promise(() => Promise.resolve(standardInput['~standard'].validate(input))).pipe(
			Effect.flatMap((result) =>
				result.issues !== undefined
					? Effect.die(new Error(result.issues.map((issue) => issue.message).join(', ')))
					: tool.execute(result.value, testToolContext(execution)),
			),
		)
	}
	return Effect.fail(new Tool.Error({ message: 'Test tools require a decodable input schema.' }))
}
