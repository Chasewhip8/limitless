import { defineConfig } from 'vitest/config'

export default defineConfig({
	test: {
		globals: false,
		include: ['plugins/*/test/**/*.test.ts', 'clients/*/test/**/*.test.ts'],
		passWithNoTests: false,
		pool: 'forks',
		poolOptions: {
			forks: {
				singleFork: true,
			},
		},
	},
})
