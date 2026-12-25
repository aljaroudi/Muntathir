import { Database } from 'bun:sqlite'
import { closeSync, openSync } from 'node:fs'
import { join } from 'node:path'
import type { Context } from 'grammy'
import type { Locale } from '../core/i18n.ts'

const copy = {
  en: {
    prompt: 'Reply to this message with your support question. We save your question and Telegram ID so we can answer here.',
    received: 'Your support question was saved.',
    sent: 'Reply sent.',
    unavailable: 'Telegram support is currently unavailable.',
  },
  ar: {
    prompt: 'رد على هذه الرسالة بسؤالك للدعم. نحفظ سؤالك ومعرّف حسابك في تيليجرام لنتمكن من الرد عليك هنا.',
    received: 'تم حفظ سؤالك للدعم.',
    sent: 'تم إرسال الرد.',
    unavailable: 'الدعم عبر تيليجرام غير متاح حالياً.',
  },
}

export function isSupportPrompt(text?: string) {
  return text === copy.en.prompt || text === copy.ar.prompt
}

export async function promptSupport(context: Context, locale: Locale, available: boolean) {
  await context.reply(available ? copy[locale].prompt : copy[locale].unavailable, {
    reply_markup: available ? { force_reply: true } : undefined,
  })
}

export class Support {
  private readonly db: Database

  constructor(directory: string, private readonly owner: number) {
    const path = join(directory, 'support.db')
    closeSync(openSync(path, 'a', 0o600))
    this.db = new Database(path)
    this.db.run(`CREATE TABLE IF NOT EXISTS request (
      sender INTEGER NOT NULL,
      message INTEGER NOT NULL,
      question TEXT NOT NULL,
      owner INTEGER NOT NULL,
      notification INTEGER,
      PRIMARY KEY (sender, message)
    )`)
  }

  async handle(context: Context, locale: Locale): Promise<boolean> {
    const { chat, message, api } = context
    const reply = message?.reply_to_message
    if (chat?.type !== 'private' || !message?.text || reply?.from?.id !== context.me.id) return false

    if (chat.id === this.owner) {
      const request = this.db.query<{ sender: number }, [number, number]>(
        'SELECT sender FROM request WHERE owner = ? AND notification = ?',
      ).get(this.owner, reply.message_id)
      if (request) {
        await api.sendMessage(request.sender, message.text)
        await context.reply(copy[locale].sent)
        return true
      }
    }

    if (!isSupportPrompt(reply.text)) return false
    this.db.run(
      'INSERT OR IGNORE INTO request (sender, message, question, owner) VALUES (?, ?, ?, ?)',
      [chat.id, message.message_id, message.text, this.owner],
    )
    const request = this.db.query<{ notification: number | null }, [number, number]>(
      'SELECT notification FROM request WHERE sender = ? AND message = ?',
    ).get(chat.id, message.message_id)!
    if (request.notification === null) {
      const notice = await api.forwardMessage(this.owner, chat.id, message.message_id)
      this.db.run(
        'UPDATE request SET owner = ?, notification = ? WHERE sender = ? AND message = ?',
        [this.owner, notice.message_id, chat.id, message.message_id],
      )
    }
    await context.reply(copy[locale].received)
    return true
  }
}
