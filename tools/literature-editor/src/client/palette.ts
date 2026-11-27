import { rank } from "./fuzzy.ts";
import { label, type Command } from "./keys.ts";

const recentKey = "literature-editor-recent-commands";
type Mode =
  | { type: "search" }
  | { type: "ask"; command: Command }
  | { type: "confirm"; command: Command; message: string };

/** ⌘K: fuzzy command search with recents, value prompts and confirm steps. */
export function createPalette(options: {
  dialog: HTMLDialogElement;
  commands: () => Command[];
  closed: () => void;
}) {
  const { dialog } = options;
  const input = dialog.querySelector("input")!;
  const results = dialog.querySelector<HTMLElement>("[role=listbox]")!;
  const prompt = dialog.querySelector<HTMLElement>(".prompt")!;
  let mode: Mode = { type: "search" };
  let only: ((c: Command) => boolean) | undefined;
  let placeholder = "Type a command…";
  let rows: Command[] = [];
  let active = 0;
  let recent: string[] = [];
  try {
    recent = JSON.parse(localStorage.getItem(recentKey) ?? "[]");
  } catch {}

  function remember(id: string) {
    recent = [id, ...recent.filter((r) => r !== id)].slice(0, 6);
    try {
      localStorage.setItem(recentKey, JSON.stringify(recent));
    } catch {}
  }
  function close() {
    only = undefined;
    if (dialog.open) dialog.close();
    options.closed();
  }
  function run(command: Command, value?: string) {
    remember(command.id);
    close();
    if (command.ask && value !== undefined) command.ask.run(value);
    else command.run();
  }
  function choose(command: Command) {
    if (command.ask) {
      mode = { type: "ask", command };
      input.value = "";
      return render();
    }
    const message = command.confirm?.();
    if (message) {
      mode = { type: "confirm", command, message };
      input.value = "";
      return render();
    }
    run(command);
  }
  function render() {
    prompt.hidden = mode.type === "search";
    input.readOnly = mode.type === "confirm";
    if (mode.type !== "search") {
      prompt.textContent = mode.command.label;
      input.placeholder =
        mode.type === "ask" ? mode.command.ask!.placeholder : "Press ↵ to confirm, Esc to go back";
      results.replaceChildren();
      if (mode.type === "confirm") {
        const p = document.createElement("p");
        p.className = "confirm";
        p.textContent = mode.message;
        results.append(p);
      }
      return;
    }
    input.placeholder = placeholder;
    const query = input.value;
    const all = options.commands().filter((c) => c.palette !== false && (!only || only(c)));
    const available = all.filter((c) => !c.unavailable?.());
    if (query.trim()) {
      rows = rank(
        available,
        query,
        (c) => c.label + " " + c.group + " " + c.id.replace(/[.-]/g, " "),
        (c) => c.aliases ?? [],
      );
    } else {
      const byId = new Map(available.map((c) => [c.id, c]));
      const first = recent.map((id) => byId.get(id)).filter((c): c is Command => !!c);
      rows = [...first, ...available.filter((c) => !first.includes(c))];
    }
    const blocked = query.trim()
      ? rank(
          all.filter((c) => c.unavailable?.()),
          query,
          (c) => c.label,
        ).slice(0, 3)
      : [];
    active = Math.min(active, Math.max(0, rows.length - 1));
    results.replaceChildren(
      ...rows.map((c, i) => row(c, i)),
      ...blocked.map((c) => row(c, -1, String(c.unavailable!()))),
    );
    if (!rows.length && !blocked.length) {
      const p = document.createElement("p");
      p.className = "empty";
      p.textContent = "No matching commands.";
      results.append(p);
    }
    highlight();
  }
  function row(c: Command, i: number, reason?: string) {
    const el = document.createElement("div");
    el.className = "row";
    el.setAttribute("role", "option");
    if (reason) el.setAttribute("aria-disabled", "true");
    else el.id = "cmd-" + i;
    el.innerHTML = `<span class="group"></span><span class="name"></span><span class="keys"></span>`;
    el.querySelector(".group")!.textContent = c.group;
    el.querySelector(".name")!.textContent = c.label;
    el.querySelector(".keys")!.replaceChildren(
      ...(reason
        ? [Object.assign(document.createElement("em"), { textContent: reason })]
        : (c.keys ?? [])
            .slice(0, 1)
            .map((k) => Object.assign(document.createElement("kbd"), { textContent: label(k) }))),
    );
    if (!reason) {
      el.onmousedown = (e) => e.preventDefault();
      el.onclick = () => choose(c);
      el.onmousemove = () => {
        if (active !== i) {
          active = i;
          highlight();
        }
      };
    }
    return el;
  }
  function highlight() {
    results.querySelectorAll(".row").forEach((el) => {
      const current = el.id === "cmd-" + active;
      el.classList.toggle("current", current);
      el.setAttribute("aria-selected", String(current));
      if (current) el.scrollIntoView({ block: "nearest" });
    });
    input.setAttribute("aria-activedescendant", rows.length ? "cmd-" + active : "");
  }

  input.addEventListener("input", () => {
    active = 0;
    if (mode.type === "search") render();
  });
  input.addEventListener("keydown", (e) => {
    if (e.isComposing) return;
    if (e.key === "Enter") {
      e.preventDefault();
      if (mode.type === "ask") {
        const value = input.value.trim();
        if (value) run(mode.command, value);
      } else if (mode.type === "confirm") run(mode.command);
      else if (rows[active]) choose(rows[active]!);
    } else if (mode.type === "search" && ["ArrowDown", "ArrowUp"].includes(e.key)) {
      e.preventDefault();
      if (!rows.length) return;
      active = (active + (e.key === "ArrowUp" ? -1 : 1) + rows.length) % rows.length;
      highlight();
    }
  });
  dialog.addEventListener("cancel", (e) => {
    e.preventDefault();
    if (mode.type !== "search") {
      mode = { type: "search" };
      input.value = "";
      render();
    } else close();
  });

  return {
    /** `filter` narrows the list, e.g. to poems for quick open. */
    open(filter?: (c: Command) => boolean, hint = "Type a command…") {
      placeholder = hint;
      mode = { type: "search" };
      only = filter;
      active = 0;
      input.value = "";
      if (!dialog.open) dialog.showModal();
      render();
      input.focus();
    },
    /** Jump straight into a command's value prompt or confirm step. */
    start(command: Command) {
      if (!dialog.open) {
        only = undefined;
        dialog.showModal();
      }
      input.focus();
      choose(command);
    },
    close,
    get isOpen() {
      return dialog.open;
    },
  };
}
