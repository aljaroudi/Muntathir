import { expect, test } from 'bun:test'
import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import type { Context } from 'grammy'
import { promptSupport, Support } from '../src/server/support.ts'

test('support routes only owner replies to the original sender after restart', async () => {
  const directory = mkdtempSync(join(tmpdir(), 'telegram-support-'))
  try {
    const replies: string[] = []
    const deliveries: [number, string][] = []
    const forwards: number[][] = []
    const context = (chatID: number, text: string, replyID?: number, replyText?: string) => ({
      chat: { id: chatID, type: 'private' },
      me: { id: 100 },
      message: {
        message_id: 1,
        text,
        reply_to_message: replyID ? { message_id: replyID, from: { id: 100 }, text: replyText } : undefined,
      },
      reply: async (text: string) => replies.push(text),
      api: {
        forwardMessage: async (...arguments_: number[]) => {
          forwards.push(arguments_)
          return { message_id: 11 }
        },
        sendMessage: async (target: number, text: string) => deliveries.push([target, text]),
      },
    }) as unknown as Context

    const support = new Support(directory, 20)
    await promptSupport(context(30, '/start support'), 'en', true)
    const prompt = replies[0]!
    expect(await support.handle(context(30, 'ordinary search'), 'en')).toBe(false)
    expect(await support.handle(context(30, 'My question', 2, prompt), 'en')).toBe(true)
    expect(forwards).toEqual([[20, 30, 1]])
    expect(replies.at(-1)).toBe('Your support question was saved.')

    const restarted = new Support(directory, 20)
    expect(await restarted.handle(context(99, 'Unauthorized', 11), 'en')).toBe(false)
    expect(await restarted.handle(context(20, 'My answer', 11), 'en')).toBe(true)
    expect(deliveries).toEqual([[30, 'My answer']])
  } finally {
    rmSync(directory, { recursive: true, force: true })
  }
})
