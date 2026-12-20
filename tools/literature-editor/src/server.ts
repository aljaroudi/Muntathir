import { calendarPath, renderCalendar } from "../../../shared/scripts/events.ts";
import { networkInterfaces } from "node:os"; // Bun has no native equivalent.
import index from "./client/index.html";
import { define, type DefineRequest } from "./define.ts";
import { identify, type IdentifyRequest } from "./identify.ts";
import { fileName, validate } from "./poem.ts";
import { figureID, formatFigures, upsertFigure, type FigureEdit } from "./figures.ts";

const root = `${import.meta.dir}/../../..`;
// Every *.poem.json here ships in the iOS, macOS and Android apps.
const library = `${root}/shared/literature`;
const suffix = ".poem.json";
const figuresFile = Bun.file(`${root}/shared/figures/figures.json`);
const poemFile = (id: string) => Bun.file(`${library}/${id}${suffix}`);
const problem = (message: string, status = 400) => Response.json({ error: message }, { status });
const message = (e: unknown) => (e instanceof Error ? e.message : String(e));

async function listPoems() {
  const names = await Array.fromAsync(new Bun.Glob(`*${suffix}`).scan(library));
  return Promise.all(
    names.sort().map(async (name) => {
      const id = name.slice(0, -suffix.length);
      const { title, authors } = await poemFile(id).json();
      return { id, title, authors };
    }),
  );
}

async function verifiedFigures() {
  const { people } = await figuresFile.json();
  return new Set<string>(
    people.filter((p: { verified: boolean }) => p.verified).map((p: { id: string }) => p.id),
  );
}

/** GEMINI_API_KEY from the environment, or the backend's ignored .env that already holds it. */
async function geminiKey() {
  if (Bun.env.GEMINI_API_KEY) return Bun.env.GEMINI_API_KEY;
  const env = Bun.file(`${root}/backend/.env`);
  if (!(await env.exists())) return;
  const line = (await env.text()).split("\n").find((l) => l.startsWith("GEMINI_API_KEY="));
  return (
    line
      ?.slice("GEMINI_API_KEY=".length)
      .trim()
      .replace(/^["']|["']$/g, "") || undefined
  );
}

/** First non-internal IPv4 on this machine, for a LAN URL in the console. */
function lanAddress() {
  return Object.values(networkInterfaces())
    .flatMap((entries) => entries ?? [])
    .find((e) => e.family === "IPv4" && !e.internal && !e.address.startsWith("169.254."))?.address;
}

const server = Bun.serve({
  hostname: Bun.env.LITERATURE_EDITOR_HOST ?? "0.0.0.0",
  port: Number(Bun.env.LITERATURE_EDITOR_PORT ?? 4189),
  // Bundle the page once, without hot reloading over a poem being edited.
  development: false,
  routes: {
    "/": index,
    // Read on each request: the figure editor rewrites the file.
    "/figures.json": () => new Response(Bun.file(figuresFile.name!)),
    "/api/poems": async () => Response.json(await listPoems()),
    "/api/poems/:id": {
      async GET(req) {
        const { id } = req.params;
        const file = poemFile(id);
        if (!fileName.test(id) || !(await file.exists()))
          return problem(`No poem named ${id}.`, 404);
        return new Response(file);
      },
      async PUT(req) {
        const { id } = req.params;
        if (!fileName.test(id))
          return problem("Use lowercase letters, digits and hyphens for the file name.");
        try {
          const poem = validate(await req.json(), true, await verifiedFigures());
          if (poem.id !== id) return problem("The poem ID must match its file name.");
          await Bun.write(poemFile(id), JSON.stringify(poem, null, 2) + "\n");
          return Response.json({ saved: `shared/literature/${id}${suffix}` });
        } catch (e) {
          return problem(message(e));
        }
      },
    },
    "/api/figures/:id": {
      async PUT(req) {
        const { id } = req.params;
        if (!figureID.test(id))
          return problem("Use lowercase letters, digits and hyphens for the ID.");
        try {
          const edit = (await req.json()) as FigureEdit;
          if (edit.person?.id !== id) return problem("The figure ID must match the address.");
          const data = upsertFigure(await figuresFile.json(), edit);
          const calendar = renderCalendar(data.people);
          await Bun.write(figuresFile, formatFigures(data));
          await Bun.write(calendarPath, calendar);
          return Response.json({ saved: data.people.find((p) => p.id === id) });
        } catch (e) {
          return problem(message(e));
        }
      },
    },
    "/api/identify": {
      async POST(req) {
        const key = await geminiKey();
        if (!key) return problem("Set GEMINI_API_KEY to suggest people.", 503);
        try {
          const request = (await req.json()) as IdentifyRequest;
          if (!request.phrase?.trim() || !request.choices?.length)
            return problem("Nothing to identify.");
          return Response.json({ names: await identify(request, key) });
        } catch (e) {
          return problem(message(e), 502);
        }
      },
    },
    "/api/define": {
      async POST(req) {
        const key = await geminiKey();
        if (!key) return problem("Set GEMINI_API_KEY to suggest meanings.", 503);
        try {
          const request = (await req.json()) as DefineRequest;
          if (!request.phrase?.trim()) return problem("Nothing to define.");
          return Response.json({ body: await define(request, key) });
        } catch (e) {
          return problem(message(e), 502);
        }
      },
    },
  },
  fetch: () => new Response("Not found", { status: 404 }),
});

const localUrl = `http://127.0.0.1:${server.port}`;
const lan = lanAddress();
console.log(`Literature editor: ${localUrl}`);
if (lan) console.log(`On the LAN: http://${lan}:${server.port}`);
if (process.platform === "darwin" && process.stdout.isTTY) Bun.spawn(["open", localUrl]);
