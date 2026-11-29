import { generateText } from "ai";
import { createGoogleGenerativeAI } from "@ai-sdk/google";
import { model } from "./define.ts";

/** What the editor sends when a person note is opened without a name. */
export type IdentifyRequest = {
  title: string;
  authors: string[];
  phrase: string;
  context: string;
  /** Names the picker offers, each with the other names it goes by. */
  choices: { name: string; aliases: string[] }[];
};

const system = `You link a phrase in a poem to the person it refers to, for an annotated poetry reader.
You are given a numbered list of people. Reply with the number of the person the phrase names or refers to, as it is used in these lines.
If the phrase refers to several of them, reply with each number, separated by commas.
Reply with 0 if none of them fits or you are not sure. Reply with the numbers only.`;

export function prompt(request: IdentifyRequest) {
  return [
    `Poem: ${request.title || "(untitled)"}`,
    request.authors.length ? `Poet: ${request.authors.join("، ")}` : "",
    "",
    "People:",
    ...request.choices.map(
      (c, i) =>
        `${i + 1}. ${[c.name, ...c.aliases.filter((a) => a !== c.name)].slice(0, 12).join(" / ")}`,
    ),
    "",
    "Lines:",
    request.context.trim(),
    "",
    `Phrase: ${request.phrase.trim()}`,
  ].join("\n");
}

/** The chosen names; empty when the model picks none. */
export async function identify(request: IdentifyRequest, apiKey: string) {
  const google = createGoogleGenerativeAI({ apiKey });
  const { text } = await generateText({
    model: google(model),
    system,
    prompt: prompt(request),
    temperature: 0,
    maxOutputTokens: 40,
    providerOptions: { google: { thinkingConfig: { thinkingLevel: "low" } } },
    abortSignal: AbortSignal.timeout(20_000),
  });
  const picked = (text.match(/\d+/g) ?? []).map((n) => request.choices[Number(n) - 1]?.name);
  return [...new Set(picked.filter((name) => name != null))];
}
