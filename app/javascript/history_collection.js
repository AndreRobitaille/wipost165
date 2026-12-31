import { shareHistory } from "history_share";

// This module is loaded once, when someone opens the collection. Only the
// Post's own chapter partials contain markup. Escape search terms and data.
export function mount(catalog, { root, showHome, saveHome, skipToFooter, initial }) {
  const { homeTitle, explore } = root.dataset;
  const $ = (s, container = root) => container.querySelector(s);
  const $$ = (s, container = root) => [...container.querySelectorAll(s)];
  const esc = (v) =>
    String(v ?? "").replace(
      /[&<>"']/g,
      (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c],
    );
  const icons = {
    search: '<circle cx="10" cy="10" r="7"/><path d="m15 15 6 6"/>',
    share: '<path d="M12 15V2m-5 5 5-5 5 5M5 10H3v11h18V10h-2"/>',
    pen: '<path d="M15 5l4 4M4 16 17 3a2 2 0 0 1 4 4L8 20l-6 2z"/>',
    plus: '<path d="M12 4v16m-8-8h16"/>',
    close: '<path d="M5 5l14 14M5 19 19 5"/>',
    expand: '<path d="M3 9V3h6m6 0h6v6M3 15v6h6m6 0h6v-6"/>',
    next: '<path d="M3 12h17m-7-7 7 7-7 7"/>',
    back: '<path d="M21 12H4m7-7-7 7 7 7"/>',
  };
  const icon = (which) =>
    '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.9" aria-hidden="true">' +
    icons[which] +
    "</svg>";
  const { chapters, sources, places, stories, years, references } = catalog;
  const byId = (rows) => Object.fromEntries(rows.map((r) => [r.id, r]));
  const prints = byId(sources),
    locales = byId(places);
  const ref = { ...references, ...years.references };
  const timeline = chapters.filter((chapter) => chapter.timeline);
  const data = new Map();
  const routes = new Map();
  const spell = (str) =>
    String(str || "")
      .normalize("NFD")
      .replace(/\p{M}/gu, "")
      .toLowerCase()
      .replace(/[.’']/g, "")
      .replace(/-\s*\n\s*/g, "")
      .replace(/[^a-z0-9]+/g, " ")
      .trim();
  const normalize = (str) =>
    spell(str)
      .replace(/\bsnow ?fest(ival)?\b/g, "snow festival")
      .replace(/\b(ww ?ii|ww2|world war 2)\b/g, "world war ii")
      .replace(/\b(ww ?i|ww1|world war 1)\b/g, "world war i");
  const labels = {
    person: "People in photographs",
    place: "Places",
    story: "Stories",
    report: "Reports",
    photo: "Photographs",
    document: "Documents",
    chapter: "Chapters",
  };
  const add = (item) => {
    item.key = item.type + "/" + item.id;
    item.path = (["photo", "document"].includes(item.type) ? "source" : item.type) + "/" + item.id;
    item.address = new URL(item.share.url).pathname;
    routes.set(item.address, item.path);
    item.norm = normalize(item.title);
    item.search = normalize([item.title, item.date, item.body, item.extra].join(" "));
    item.words = new Set(item.search.split(" "));
    item.years = String(item.date).match(/\b(?:19|20)\d\d\b/g) || [];
    data.set(item.path, item);
  };
  for (const s of stories) {
    for (const f of s.frames) {
      const supporting = [f.image, f.paired, f.cite].map((id) => prints[id]?.title);
      const aliases = {
        "walsh-field": "Snow Festival Snowfest July snowball fight",
        "vietnam-panel": "Thomas John Blaha Edward Joseph Brefczynski",
        "corps-photo": "Squadron 165 Hirvela",
        "memorial-drive": "Memorial Drive",
      }[f.id];
      add({
        type: "story",
        share: f.share,
        id: f.id,
        title: f.heading,
        date: f.time,
        body: f.text,
        image: f.image,
        extra: [
          s.title,
          f.index_title,
          aliases,
          ...supporting,
          ...(f.records || []).map((r) => r.summary),
          ...(f.rolls || []).flat(),
        ].join(" "),
        s,
        f,
        chapter: f.chapter || s.chapter,
      });
    }
    for (const p of s.people || []) {
      add({
        type: "person",
        share: p.share,
        id: p.id,
        title: p.name,
        date: s.frames[0].time,
        body: p.description,
        extra: s.title,
        image: s.cover,
        s,
        p,
        chapter: s.chapter,
      });
    }
  }
  for (const p of places)
    add({ type: "place", id: p.id, title: p.name, date: p.where, body: p.text, image: p.links[0].image, share: p.share });
  for (const r of years.reports)
    add({
      type: "report",
      share: r.share,
      id: r.id,
      title: r.title,
      date: r.date,
      body: r.body,
      image: r.image,
      extra: [r.caption, r.label, ...(r.records || []).flat().filter((_, i) => i % 3)].join(" "),
      r,
      chapter: r.chapter,
    });
  for (const c of chapters)
    add({
      type: "chapter",
      share: c.share,
      id: c.id,
      title: c.title,
      date: String(c.year),
      body: c.intro,
      image: c.sources[0],
      extra: c.plain,
      c,
      chapter: c.id,
    });
  for (const o of sources)
    add({
      type: o.kind === "Photograph" ? "photo" : "document",
      share: o.share,
      id: o.id,
      title: o.title,
      date: o.date,
      body: o.note,
      image: o.id,
      extra: [o.alt, o.text, o.credit, o.kind].join(" "),
      o,
      chapter: o.chapter,
    });
  const rows = [...data.values()];
  // Let readers omit spaces in the initials and surnames printed below a
  // group photo. Use only the recorded spellings, never inferred relatives.
  const photoNames = new Map();
  for (const name of rows.flatMap((i) => i.p ? [i.norm] : (i.o?.pictured || []).map(normalize))) {
    const initials = name.replace(/^([a-z]) ([a-z]) /, "$1$2 ");
    if (initials !== name) photoNames.set(initials, name);
    const surname = name.match(/\bde [a-z]+$/)?.[0];
    if (surname) {
      const joined = surname.replace(" ", "");
      for (const form of [name, initials, surname])
        photoNames.set(form.replace(surname, joined), form === surname ? surname : name);
    }
  }
  const href = (path) => data.get(path)?.address || "#" + view + (path ? "/" + path : "");
  const link = (path, body, cls = "") =>
    '<a class="' + cls + '" href="' + esc(href(path)) + '">' + body + "</a>";
  const findPath = (q = "", type = "", decade = "", page = 1) => {
    const args = new URLSearchParams();
    for (const [k, v] of Object.entries({ q, type, decade, page: page > 1 ? page : "" })) if (v) args.set(k, v);
    return "find" + (args.size ? "?" + args : "");
  };
  const image = (id, small = false, alt = true) => {
    const o = prints[id];
    if (!o) return "";
    return (
      "<img " +
      (small ? 'loading="lazy" ' : "") +
      'data-print="' + esc(o.id) + '" src="' +
      esc(small ? o.thumbnail : o.image) +
      '" alt="' +
      (alt ? esc(o.alt) : "") +
      '" width="' +
      o.width +
      '" height="' +
      o.height +
      '">'
    );
  };
  const featured = [
    "corps-community-house",
    "snow-throw",
    "wall-2019",
    "flag",
    "membership-print-58",
    "braun-group",
    "sal-may-1936",
    "handshake-wall",
    "tank-family",
    "forest-salute",
    "guard-line",
    "day-book",
  ];
  const decadeList = Array.from({ length: 12 }, (_, i) => 1910 + 10 * i);
  // A caption may name the person who identified a relative, or explain
  // who missed the sitting. Do not present that mention as a named pin.
  function photoNote(i, term) {
    if (!i.p || !term) return false;
    const name = i.norm.split(" ");
    return term.split(" ").some((word) => !name.includes(word) && !/^(19|20)\d\ds?$/.test(word));
  }
  function score(i, q, decade) {
    if (decade && !i.years.some((y) => Number(y) >= decade && Number(y) < decade + 10)) return -1;
    if (!q) return 0;
    const words = q.split(" ");
    if (
      !words.every(
        (w) => i.words.has(w) || (/^(19|20)\d0s$/.test(w) && i.years.some((y) => y.startsWith(w.slice(0, 3)))),
      )
    )
      return -1;
    const phrase = (str) => (" " + str + " ").includes(" " + q + " ");
    const bonus = i.p && !photoNote(i, q) ? 34 : i.type === "place" ? 15 : i.type === "story" ? 9 : 0;
    return (
      bonus +
      100 * Number(i.norm === q) +
      34 * Number(phrase(i.norm)) +
      20 * Number(phrase(i.search)) +
      8 * words.filter((w) => i.norm.split(" ").includes(w)).length +
      60 * words.filter((w) => i.years.includes(w)).length +
      (q === "snow festival" && ["walsh-field", "snow-throw"].includes(i.id) ? 90 : 0) +
      (q === "hamilton" && ["factory", "hamilton", "hamilton-five"].includes(i.id) ? 60 : 0)
    );
  }
  function searchTerm(q) {
    const term = normalize(q)
      .replace(/^how (?:did|does) (.+?) get its name$/, "$1")
      .replace(/^why (?!is |was )/, "")
      .replace(
        /^(?:why (?:is|was) (?:it|this|the road) (?:named|called)|show me|pictures of|photos of|what is|who was|tell me about) /,
        "",
      );
    return photoNames.get(term) || term;
  }
  function matches(q, decade) {
    const term = searchTerm(q);
    const picks = rows.map((i) => ({ i, n: score(i, term, +decade) })).filter((x) => x.n >= 0);
    if (term) picks.sort((a, b) => b.n - a.n);
    else if (decade) picks.sort((a, b) => Number(a.i.years[0]) - Number(b.i.years[0]));
    else
      picks.sort((a, b) => (featured.indexOf(a.i.image) + 1 || 999) - (featured.indexOf(b.i.image) + 1 || 999));
    return picks.map((x) => x.i);
  }
  // Offsets in normalized text do not line up with the printed initials,
  // punctuation or line breaks. Keep offsets into the unmodified source.
  function passage(text, term) {
    if (!text || !term) return;
    const words = term.split(" ");
    const tokens = [...text.matchAll(/[\p{L}\p{M}\d]+(?:[.’'][\p{L}\p{M}\d]+)*/gu)];
    const values = tokens.map((m) => spell(m[0]));
    const first = values.findIndex((_, n) => words.every((word, k) => word === values[n + k]));
    if (first < 0) return;
    const last = tokens[first + words.length - 1];
    return { start: tokens[first].index, end: last.index + last[0].length };
  }
  function markedText(text, hit, focusable = false) {
    if (!hit) return esc(text);
    return esc(text.slice(0, hit.start)) +
      (focusable ? '<mark tabindex="-1">' : "<mark>") +
      esc(text.slice(hit.start, hit.end)) + "</mark>" + esc(text.slice(hit.end));
  }
  function brief(i, q) {
    const term = searchTerm(q);
    const parts = [
      i.o?.kind === "Record" ? i.o.alt : null, i.body, i.c?.plain, i.o?.alt, i.r?.caption,
      ...(i.r?.records || []).map((r) => r[2]), ...(i.f?.records || []).map((r) => r.summary),
    ].filter(Boolean);
    for (const part of parts) {
      const hit = passage(part, term);
      if (!hit) continue;
      const start = hit.start < 75 ? 0 : Math.max(0, part.lastIndexOf(" ", hit.start - 45));
      const end = Math.max(start + 158, hit.end);
      return (start ? "…" : "") + markedText(part.slice(start, end), { start: hit.start - start, end: hit.end - start }) +
        (part.length > end ? "…" : "");
    }
    // Keep the original transcription on its source page. A name can occur
    // there even when neither the title nor the editor's note mentions it.
    const text = i.o?.text;
    const hit = passage(text, term);
    if (hit) return "<small>Match in the transcription</small><mark>" + esc(text.slice(hit.start, hit.end)) + "</mark>";
    const separate = term.includes(" ") && !(" " + i.search + " ").includes(" " + term + " ");
    const line = parts[0] || "";
    return (separate ? "<small>Words appear separately</small>" : "") +
      esc(line.slice(0, 158)) + (line.length > 158 ? "…" : "");
  }
  const pathFor = (id) => (data.has("story/" + id) ? "story/" + id : "person/" + id);
  const annotated = (id) => stories.find((s) => s.people && s.cover === id);
  function figure(id, caption, s, person, showCaption = true, focus) {
    const o = prints[id];
    if (!o) return "";
    const detail = focus || o.detail;
    const pins =
      s?.people
        ?.map((p, n) => {
          const y = p.pointer ? p.y : Math.max(9, p.y - (n % 2 ? 26 : 10));
          const end = p.y + ({ up: -7, down: 10 }[p.pointer] || 0);
          const line =
            '<svg class="pointer" aria-hidden="true"><line x1="' +
            p.x +
            '%" y1="' +
            y +
            '%" x2="' +
            p.x +
            '%" y2="' +
            end +
            '%"/></svg>';
          return (
            line +
            '<a href="' +
            href("person/" + p.id) +
            '" class="pin ' +
            (p === person ? "picked" : "") +
            '" style="left:' +
            p.x +
            "%;top:" +
            y +
            '%" aria-label="' +
            (n + 1) + ". " + esc(p.name) +
            '">' +
            (n + 1) +
            "</a>"
          );
        })
        .join("") || "";
    // Reserve the fitted image before it decodes. Otherwise numbered links
    // collapse into a row and the transcript can move after a reader jumps to it.
    const bounds = `width:min(100%, ${70 * o.width / o.height}vh, ${o.width}px);aspect-ratio:${o.width}/${o.height}`;
    return (
      `<figure><div class="mount"><div class="picture" style="${bounds}">` +
      image(id) +
      pins +
      '</div></div><figcaption><button data-zoom="' +
      id +
      '">' +
      icon("expand") +
      " Enlarge</button>" +
      (detail ? detailButton(id, detail.label, detail.bounds) : "") +
      (showCaption ? `<span>${esc(caption || o.title)} · ${esc(o.date)}</span>` : "") +
      "</figcaption></figure>"
    );
  }
  function detailButton(id, label, bounds) {
    const region = bounds ? ' data-bounds="' + esc(bounds.join(" ")) + '"' : "";
    return '<button class="detail" data-zoom="' + esc(id) + '"' + region + '>' + icon("expand") + esc(label) + '</button>';
  }
  function evidence(i) {
    const { f, r, p } = i;
    const paired = r?.pair ? years.pairs[r.pair].pictures.map((part) => part.image) : [];
    const ids = new Set([i.image, f?.paired, f?.cite, f?.alsoRecord, p?.source, r?.document?.[0], ...paired]);
    const sourceLinks = [...ids].filter((id) => prints[id]).map((id) => teaser(data.get("source/" + id)));
    const refs = [
      f?.via,
      f?.also,
      ...(f?.references || []),
      ...(f?.records || []).map((e) => e.source),
      ...(r?.records || []).map((a) => a[0]),
    ];
    const citations = [...new Set(refs)]
      .filter((x) => ref[x])
      .map((id) => '<p><a href="' + esc(ref[id].url) + '">' + esc(ref[id].label) + "</a></p>");
    return [...sourceLinks, ...citations].join("");
  }
  function zoom(id, entry = current, bounds) {
    const box = $("#enlarged"),
      o = prints[id],
      original = originalLink(o),
      inFrame = entry && entry.image === id && (entry.p || entry.f);
    box.innerHTML =
      '<div class="tools"><button data-dismiss aria-label="Close enlarged view">' +
      icon("close") +
      ' Close</button><button data-size="out" aria-label="Zoom out">−</button><button data-size="1">Fit</button><button data-size="in" aria-label="Zoom in">+</button><button data-share="' +
      (inFrame ? entry.path : "source/" + id) +
      '">' +
      icon("share") +
      ' Share</button></div><div class="pan" tabindex="0" aria-label="Scrollable original">' +
      image(id) +
      '</div><p id="photo-title">' +
      esc((entry?.p ? entry.title + " · " : "") + o.title + " · " + o.date + " · " + o.credit) +
      (original ? " · " + original : "") + "</p>";
    box.showModal();
    const img = $("img", box),
      pane = $(".pan", box);
    const size = Math.min((pane.clientWidth - 2) / o.width, (pane.clientHeight - 2) / o.height) * o.width;
    const maximum = Math.max(8, 2 * o.width / size);
    let scale = 1;
    function resize(factor) {
      const old = scale;
      scale = Math.max(1, Math.min(maximum, scale * factor));
      const x = (pane.scrollLeft + pane.clientWidth / 2) / img.width;
      const y =
        img.height <= pane.clientHeight && entry?.type === "person"
          ? entry.p.y / 100
          : (pane.scrollTop + pane.clientHeight / 2) / img.height;
      img.style.width = size * scale + "px";
      pane.scrollLeft =
        (old === 1 ? (entry?.type === "person" ? entry.p.x / 100 : 0.5) : x) * img.width - pane.clientWidth / 2;
      pane.scrollTop =
        (old === 1 ? (entry?.type === "person" ? entry.p.y / 100 : 0.5) : y) * img.height -
        pane.clientHeight / 2;
      $('[data-size="out"]', box).disabled = scale === 1;
      $('[data-size="in"]', box).disabled = scale === maximum;
    }
    $$("[data-size]", box).forEach(
      (b) =>
        (b.onclick = () =>
          resize(b.dataset.size === "in" ? 1.5 : b.dataset.size === "out" ? 1 / 1.5 : 1 / scale)),
    );
    resize(1);
    if (bounds) {
      const [x, y, width, height] = bounds;
      const fit = Math.min(pane.clientWidth / width, pane.clientHeight / height);
      resize(0.9 * fit * o.width / size);
      pane.scrollLeft = (x + width / 2) * img.width / o.width - pane.clientWidth / 2;
      pane.scrollTop = (y + height / 2) * img.height / o.height - pane.clientHeight / 2;
    }
  }

  const view = "history";
  let current, route, query;
  icons.right = '<path d="m9 5 7 7-7 7"/>';
  const arrow = icon("right");
  const next = icon("next");
  const thumb = (id) => image(id, true, false);
  const action = (path, label, kind = "control") => link(path, label, kind);
  function addButton(mode, label, iconName = "plus") {
    let url = root.dataset.contribute;
    if (mode !== "new") {
      const key = mode === "identify" ? "source-" + current.image : itemKey(current);
      url += "?" + new URLSearchParams({ kind: mode, item: key });
    }
    return '<a class="control" data-add="' + mode + '" href="' + esc(url) + '">' + icon(iconName) + label + '</a>';
  }
  function itemKey(i) {
    if (i.o) return "source-" + i.id;
    if (i.c) return "chapter-" + i.id;
    if (i.r) return "years-" + i.id;
    if (i.type === "place") return "see-map-" + i.id;
    return "see-" + i.id;
  }
  const opener = (path, photo, label, sub) =>
    link(
      path,
      `${photo}<span><strong>${esc(label)}</strong>${sub ? `<small>${esc(sub)}</small>` : ""}</span>${arrow}`,
      "opener",
    );
  const teaser = (item, title = item.title) => opener(item.path, thumb(item.image), title, item.date);
  const portrait = (path, label, date) => {
    const i = data.get(path);
    return link(
      path,
      `<span class="print">${thumb(i.image)}</span>
      <span class="photo-label"><span><small>${esc(date || i.date)}</small><strong>${esc(label || i.title)}</strong></span>${arrow}</span>`,
      "portrait",
    );
  };
  const searchForm = (value = "") => `<form role="search">
    <label for="look">Search by name, place, event or year</label>
    <div><input id="look" type="search" value="${esc(value)}" placeholder="Try Snowfest or 1946" maxlength="140" autocomplete="off" enterkeyhint="search" />
    <button class="primary" type="submit">${icon("search")}Search</button></div>
  </form>`;
  const contributeButton = () => addButton("new", "Add a photo or story");
  const mapImage =
    '<img width="1625" height="1450" alt="Two Rivers, with its rivers meeting at the harbor" src="' + esc(catalog.map) + '">';
  const pageSize = 6;
  // Invite identifications on group pictures. Future albums can mark these in their source records.
  const groupPhotos = new Set([
    "drill-team",
    "drill-1928",
    "braun-group",
    "wwii-drill-print",
    "drill-parade",
    "snow-march",
    "snow-lineup",
    "snow-scramble",
    "snow-throw",
    "sal-may-1936",
    "sons-braun",
    "sons-leaders",
    "krenke-procession",
    "forest-salute",
    "tank-family",
    "dimes-table",
    "dimes-signing",
    "membership-print-58",
    "junior-rotarians",
    "delegates-2019",
    "sons-meeting",
    "color-guards",
    "wall-neighbors",
    "sons-planning",
    "sons-elected",
    "salute-1977",
    "graves-1986",
    "flags-1990",
    "blue-star-behringers",
    "guard-line",
    "subfest-guard",
    "roll-police",
    "war-certificates",
  ]);
  const terms = () => ({
    q: (query.get("q") || "").slice(0, 140),
    type: Object.hasOwn(labels, query.get("type")) ? query.get("type") : "",
    decade: decadeList.includes(+query.get("decade")) ? +query.get("decade") : 0,
  });
  // Keep an undated photograph in the album without guessing its date from a related story.
  const pressPhoto = (i) => i.o?.kind === "Newspaper" && Array.isArray(i.o.pictured);
  const inAlbum = (i) => i.type === "photo" || pressPhoto(i);
  // A credit or the accompanying article can mention someone outside the picture.
  // Match one reviewed name at a time, without inventing a numbered position.
  function picturedName(i, term) {
    if (!term || !i.o?.pictured?.length) return;
    const words = term.split(" ").filter((w) => !/^(19|20)\d\ds?$/.test(w));
    if (!words.length) return;
    return i.o.pictured.find((name) => {
      const parts = normalize(name).split(" ");
      // A caption using a husband's name identifies his wife.
      if (parts[0] === "mrs" && !words.includes("mrs")) return term === parts.at(-1);
      return words.every((w) => parts.includes(w));
    });
  }
  function matchesType(i, type, term) {
    if (!type || type === i.type) return true;
    if (type === "photo") return inAlbum(i);
    return type === "person" && (term ? picturedName(i, term) : i.o?.pictured?.length);
  }
  const photographs = matches("", 0).filter(inAlbum);
  const photoAlbums = new Map([["", photographs]]);
  for (const decade of decadeList) {
    const items = photographs.filter((i) => i.years.some((y) => +y >= decade && +y < decade + 10));
    if (items.length) photoAlbums.set(decade + "s", items);
  }
  const undated = photographs.filter((i) => !i.years.length);
  if (undated.length) photoAlbums.set("Undated", undated);
  function photoList(params) {
    return photoAlbums.get(params.get("years")) || photographs;
  }
  function photoDates() {
    const choices = [...photoAlbums].map(
      ([value, list]) =>
        `<option value="${value}" ${query.get("years") === value ? "selected" : ""}>${value || "All years"} (${list.length})</option>`,
    );
    return `<label class="photo-dates">Show photos from <select id="photo-dates">${choices.join("")}</select></label>`;
  }
  function listFor(path) {
    const { q, type, decade } = terms();
    switch (path) {
      case "photos":
        return photoList(query);
      case "stories":
        return stories.flatMap((s) => s.frames.filter((f, n) => !n || f.index_title).map((f) => data.get("story/" + f.id)));
      case "chapters":
        return chapters.map((c) => data.get("chapter/" + c.id));
      case "find": {
        if (type === "report" && !q && !decade) return years.reports.map((r) => data.get("report/" + r.id));
        const term = searchTerm(q);
        return matches(q, decade).filter((i) => matchesType(i, type, term));
      }
      default:
        return [];
    }
  }
  // Each route has at most one long list. Keep earlier links in place while
  // appending so focus, scroll position and any open controls stay put.
  let pendingList;
  function continuousList(items, card, classes = "", first = pageSize) {
    const legacyPage = parseInt(query.get("page"), 10) || 0;
    // Bookmarks from the button-based reader used twelve items per page.
    const count = Math.max(first, history.state?.shown || 0, legacyPage * 12);
    if (count < items.length) pendingList = { items, card, batch: first };
    return `${count < items.length ? '<button class="skip-list">Skip to footer</button>' : ""}
      <div id="history-list" class="${classes}">${items.slice(0, count).map(card).join("")}</div>`;
  }
  function checkListEnd() {
    if (!pendingList) return;
    const { list, items, card, batch, lastY } = pendingList;
    pendingList.lastY = scrollY;
    if (scrollY < lastY) pendingList.skipping = false;
    // Only the bottom edge counts. Seeing the top of a tall card isn't enough.
    const fits = document.documentElement.scrollHeight <= innerHeight;
    if (pendingList.skipping || (!fits && scrollY <= lastY) || list.getBoundingClientRect().bottom > innerHeight + 1) return;
    const start = list.childElementCount;
    list.insertAdjacentHTML("beforeend", items.slice(start, start + batch).map(card).join(""));
    const count = list.childElementCount;
    $("#status").textContent = `Showing ${count} of ${items.length}.`;
    if (count === items.length) {
      $(".skip-list").remove();
      pendingList = null;
    } else if (fits) requestAnimationFrame(checkListEnd);
  }
  function watchList() {
    if (!pendingList) return;
    pendingList.list = $("#history-list");
    pendingList.lastY = scrollY;
    $(".skip-list").addEventListener("click", () => {
      pendingList.skipping = true;
      skipToFooter();
    });
    requestAnimationFrame(checkListEnd);
  }
  window.addEventListener("scroll", checkListEnd, { passive: true });
  window.addEventListener("resize", checkListEnd);
  function book(path) {
    const list = listFor(path);
    if (path === "photos") {
      const card = (i) => portrait(i.path, i.title, pressPhoto(i) ? "Newspaper photo · " + i.date : i.date);
      return `<div class="bound"><div class="album-head"><h1>Photographs</h1>${photoDates()}</div>
      ${continuousList(list, card, "three album")}</div>`;
    }
    if (path === "stories") {
      // A stable index independent of the order of featured cards. Keep every
      // title available to Find on Page without fetching its thumbnail.
      const title = (i) => i.f.index_title || i.s.title;
      list.sort((a, b) => title(a).localeCompare(title(b), "en"));
      return `<div class="column"><h1>All story titles</h1>
        ${list.map((i) => opener(i.path, "", title(i), i.date)).join("")}</div>`;
    }
    const others = list.filter((i) => !i.c.timeline);
    return `<div class="column"><h1>Chapters</h1>
      ${teaser(data.get("chapter/last-bugle"), "The Last Bugle · Two Rivers names and issue dates")}
      ${disclosure("More stories", others.map((i) => opener(i.path, "", i.title, i.date)).join(""))}
      <h2>Timeline</h2>${continuousList(list.filter((i) => i.c.timeline), (i) => teaser(i))}</div>`;
  }
  function decades() {
    return `<div class="column"><h1>Choose a decade</h1>
    <div class="eras">${decadeList.map((year) => action(findPath("", "", year), year + "s " + arrow)).join("")}</div></div>`;
  }
  const kindNames = {
    story: "Story",
    report: "Account",
    chapter: "Chapter",
    person: "In a photo",
    place: "Place",
    photo: "Photo",
    document: "Original document",
  };
  function displayTitle(i) {
    if (i.path === "source/closing-taps") return "Memorial Day program in Two Rivers";
    return i.title;
  }
  function result(i, q) {
    const term = searchTerm(q);
    const name = picturedName(i, term);
    let label = pressPhoto(i) ? "Newspaper photo" : kindNames[i.type];
    if (i.r?.photo) label = "Photograph";
    if (i.r?.supporting) label = "Notice";
    if (photoNote(i, term)) label = "Photo note";
    if (name) label = "Pictured";
    const excerpt = name ? "<mark>" + esc(name) + "</mark>" : brief(i, q);
    return link(
      i.path,
      `${thumb(i.image)}<span><small>${esc(label)} · ${esc(i.date)}</small>
    <strong>${esc(displayTitle(i))}</strong><span class="extract">${excerpt}</span></span>${arrow}`,
      "opener match",
    );
  }
  function otherPlace(q) {
    const words = " " + normalize(q) + " ";
    const place = places.find((p) =>
      [p.name, p.label].some((name) => words.includes(" " + normalize(name) + " ")),
    );
    return place
      ? teaser(data.get("place/" + place.id), "Explore " + place.name)
      : action("photos", "Browse photos " + next);
  }
  function find() {
    const { q, type, decade } = terms();
    const results = listFor("find");
    const browsing = type === "report" && !q;
    const list = browsing ? results.filter((i) => !i.r.supporting) : results;
    const notices = browsing ? results.filter((i) => i.r.supporting) : [];
    const all = matches(q, decade);
    const term = searchTerm(q);
    const options = Object.entries(labels)
      .map(([key, label]) =>
        all.some((i) => matchesType(i, key, term)) || key === type
          ? `<option value="${key}" ${type === key ? "selected" : ""}>${key === "report" ? "Accounts" : label}</option>`
          : "",
      )
      .join("");
    const selection = [q ? `“${q}”` : "", decade ? decade + "s" : ""].filter(Boolean).join(" · ");
    const heading =
      (type === "report" ? "Accounts" : type ? labels[type] : "Results") +
      (selection ? " for " + selection : "");
    return `<div class="column results">${searchForm(q)}
      <h1>${esc(heading)}</h1>
      ${disclosure("More notices by year", notices.map((i) => opener(i.path, "", i.title, i.date)).join(""))}
      ${
        all.length
          ? `<div class="refine"><span role="status">${list.length} ${list.length === 1 ? "match" : "matches"}</span>
        <label>Show <select id="type"><option value="">Everything</option>${options}</select></label></div>`
          : ""
      }
      ${
        list.length
          ? continuousList(list, (i) => result(i, q))
          : `<div class="nothing"><h2>No matches</h2>
          <p>Try a last name on its own, the name of a building or just a year.</p>
          ${type || decade ? action(findPath(q), "Search all of history " + next) : otherPlace(q)}
        </div>`
      }</div>`;
  }
  function mapPage() {
    const lines = places
      .map(
        (p) =>
          `<line x1="${p.x}" y1="${p.y}" x2="${p.lx}" y2="${p.ly}"/><circle cx="${p.x}" cy="${p.y}" r="10"/>`,
      )
      .join("");
    const pins = places
      .map(
        (p, n) =>
          `<a style="left:${p.lx / 13}%;top:${p.ly / 11.6}%" href="${href("place/" + p.id)}" aria-label="${n + 1}. ${esc(p.name)}">${n + 1}</a>`,
      )
      .join("");
    return `<div class="bound"><h1>Places in Two Rivers</h1><p>Choose a number on the map or a place by name.</p>
      <div class="town"><div><div class="sheet">${mapImage}<svg viewBox="0 0 1300 1160" aria-hidden="true">${lines}</svg>${pins}</div>
        <small>Locations are approximate. <a href="https://prd-tnm.s3.amazonaws.com/StagedProducts/Maps/HistoricalTopo/PDF/WI/62500/WI_Manitowoc_503363_1954_62500_geo.pdf">1954 map from the U.S. Geological Survey</a></small></div>
      <div class="place-list">${places.map((p, n) => link("place/" + p.id, `<span>${n + 1}</span>${esc(p.name)}${arrow}`)).join("")}</div></div></div>`;
  }
  function place(i) {
    const p = locales[i.id];
    return `<div class="column"><h1>${esc(p.name)}</h1><p class="dateline">${esc(p.where)}</p>
      <p class="account">${esc(p.text)}</p>
      ${actions()}
      ${i.id === "road" ? teaser(data.get("chapter/memorial-drive"), "How Memorial Drive got its name") : ""}
      ${p.links.map((l) => opener(pathFor(l.to), thumb(l.image), l.label)).join("")}
      </div>`;
  }

  function actions(hit) {
    return `<div class="work"><button data-share>${icon("share")}Share</button>
        ${addButton("fix", "Suggest a correction", "pen")}
        ${hit ? '<button data-show-match>Show match in the transcription</button>' : ""}</div>`;
  }
  function disclosure(name, content) {
    return content ? `<details class="fold"><summary>${esc(name)}</summary>${content}</details>` : "";
  }
  function related(i) {
    const links = new Map();
    function add(path, title) {
      const target = data.get(path);
      if (target && target !== i && !links.has(path)) links.set(path, teaser(target, title));
    }
    for (const l of [i.f?.follow, i.r?.companion === "stop" ? null : i.r?.stop]) if (l) add(pathFor(l[0]), l[1]);
    if (i.r?.follow && i.r.companion !== "follow") add("report/" + i.r.follow[0], i.r.follow[1]);
    if (i.p) add(pathFor(i.p.to), i.p.link);
    if (i.f?.aside) add("story/" + i.s.id, i.s.title);
    for (const frame of i.s?.frames || []) {
      if (frame.aside) add("story/" + frame.id);
    }
    for (const l of i.s?.links || []) add(pathFor(l.to), l.label);
    if (i.o)
      for (const j of rows) {
        if (
          (j.f && [j.image, j.f.paired, j.f.cite, j.f.alsoRecord].includes(i.id)) ||
          (j.r && j.image === i.id)
        )
          add(j.path);
      }
    if (i.chapter) add("chapter/" + i.chapter);
    return disclosure(i.s?.frames.some((f) => f.aside) ? "Related accounts" : "More on this subject", [...links.values()].join(""));
  }
  function roster(s, p) {
    const names = s.people
      .map((person, n) =>
        link("person/" + person.id, `<b>${n + 1}</b> ${esc(person.name)}`, person === p ? "picked" : ""),
      )
      .join("");
    return `<section class="who"><h2>People in this photo</h2>
      <p>Choose a name or a number to see who it is.</p><div class="names">${names}</div>
      ${addButton("identify", "Identify someone in this photo", "pen")}</section>`;
  }
  function readingOrder(i) {
    return i.s.frames.filter((f) => Boolean(f.aside) === Boolean(i.f.aside));
  }
  function forward(i) {
    let before, after;
    if (i.f) {
      const sequence = readingOrder(i);
      const pos = sequence.indexOf(i.f);
      before = sequence[pos - 1]?.id;
      after = sequence[pos + 1]?.id;
      return turning(before && "story/" + before, after && "story/" + after, "Next part");
    }
    if (i.c) {
      const sequence = i.c.timeline ? timeline : chapters.filter((chapter) => !chapter.timeline);
      const pos = sequence.indexOf(i.c);
      return turning(
        pos ? "chapter/" + sequence[pos - 1].id : "",
        sequence[pos + 1] && "chapter/" + sequence[pos + 1].id,
        "Next chapter",
      );
    }
    if (inAlbum(i) && history.state?.parent?.startsWith("#history/photos")) {
      const list = photoList(new URLSearchParams(history.state.parent.split("?")[1]));
      const pos = list.indexOf(i);
      return turning(list[pos - 1]?.path, list[pos + 1]?.path, "Next photo");
    }
    return "";
  }
  function turning(before, after, prompt) {
    if (!before && !after) return "";
    return `<div class="turn">${before ? action(before, icon("back") + " Previous") : ""}
      ${after ? action(after, esc(prompt) + " " + next, "primary control") : ""}</div>`;
  }
  function comparison(part) {
    const o = prints[part.image];
    const [x, y, width, height] = part.bounds;
    const style = "width:" + (100 * o.width / width) + "%;left:" + (-100 * x / width) + "%;top:" + (-100 * y / height) + "%";
    return '<button data-zoom="' + esc(part.image) + '" data-bounds="' + esc(part.bounds.join(" ")) + '">' +
      '<span style="aspect-ratio:' + width + '/' + height + '"><img style="' + style + '" src="' + esc(o.image) +
      '" alt="' + esc(part.alt) + '"></span>' + esc(part.label) + " " + icon("expand") + "</button>";
  }
  function records(i) {
    const { r, f } = i;
    const pair = r?.pair && years.pairs[r.pair];
    const notes = [
      ...(f?.records || []).map((rec) => `<p>${esc(rec.summary)}</p>`),
      ...(r?.records || []).map((a) => `<p><b>${esc(a[1])}</b> ${esc(a[2])}</p>`),
    ].join("");
    const rolls = f?.rolls
      ? `<div class="pairs">${f.rolls.map((l, n) => `<div><b>${esc(f.labels[n])}</b><p>${l.map(esc).join("<br>")}</p></div>`).join("")}</div>`
      : "";
    return (
      notes +
      rolls +
      (r?.document ? detailButton(r.document[0], r.document[1], prints[r.document[0]]?.detail?.bounds) : "") +
      (pair
        ? `<p>${esc(pair.caption)}</p><div class="compare">${pair.pictures.map(comparison).join("")}</div>`
        : "")
    );
  }
  function originalLink(o) {
    if (o.original) {
      const label = o.original.includes("/history-originals/page-") ? "Open full newspaper page (JPG)" : "Open original scan (JPG)";
      return `<a class="original" href="${esc(o.original)}">${label}</a>`;
    }
    if (o.page_url?.startsWith("https://www.newspapers.com/image/")) {
      return `<a class="original" href="${esc(o.page_url)}">Open full newspaper page</a>`;
    }
    if (o.page_url?.startsWith("https://img1.wsimg.com/") && o.page_url.includes(".pdf#page=")) {
      return `<a class="original" href="${esc(o.page_url)}">Open full issue (PDF)</a>`;
    }
    return "";
  }
  function credit(o) {
    return `<p class="credit">${o.page_url ? `<a href="${esc(o.page_url)}">${esc(o.credit)}</a>` : esc(o.credit)}</p>`;
  }
  function reader(i) {
    if (i.type === "place") return place(i);
    if (i.c) {
      const c = i.c;
      return `<article class="column chapter">
        <p class="dateline">${c.year} · ${c.timeline ? "Timeline" : "More stories"}</p><h1>${esc(c.title)}</h1>
        ${actions()}${c.html}
        ${forward(i)}
        ${disclosure("Photos and documents", c.sources.map((id) => teaser(data.get("source/" + id))).join(""))}</article>`;
    }
    const { s, f, p, r, o } = i;
    const sequence = f && readingOrder(i);
    const group = s?.people ? s : annotated(i.image);
    const heading =
      f && s.frames.length > 1
        ? s.title + (f.aside ? " · Related account" : " · Part " + (sequence.indexOf(f) + 1) + " of " + sequence.length)
        : p
          ? s.roster_label
          : r || o
            ? (o?.kind || kindNames[i.type]) + " · " + i.date
            : i.date;
    const part = f && s.frames.length > 1 ? `<p class="when">${esc(i.date)}</p>` : "";
    // An original already names its format and date above the picture. In a
    // story or report the image can have a different date from the account.
    const visual = figure(i.image, f?.labels?.[0] || r?.caption, group, p, !o, f?.detail) +
      (f?.paired ? figure(f.paired, f.labels[1]) : "");
    const lead = f?.paired || p;
    const newspaper = r?.photo && !r.image && ref[r.records[0][0]];
    const photoLink = newspaper ? `<a class="original" href="${esc(newspaper.url)}">See the newspaper photograph</a>` : "";
    const companion = r?.companion === "follow" ? r.follow : r?.companion === "stop" ? r.stop : null;
    const nextAccount = companion ? teaser(data.get(r.companion === "stop" ? pathFor(companion[0]) : "report/" + companion[0]), companion[1]) : "";
    const account = f?.report ? action("report/" + f.report[0], esc(f.report[1])) : "";
    const body = `<div class="account"><p>${esc(i.body)}</p>${account}${photoLink}${records(i)}</div>`;
    const parent = history.state?.parent;
    const fromResults = parent?.startsWith("#history/find?");
    const hit = o?.text && fromResults &&
      passage(o.text, searchTerm(new URLSearchParams(parent.split("?")[1]).get("q")));
    const names = o?.pictured?.length
      ? disclosure("Search for people in this photo",
          '<div class="names">' + o.pictured.map((name) => action(findPath(name), esc(name))).join("") + "</div>")
      : "";
    const citations = o
      ? names + credit(o) + originalLink(o) +
        (o.text ? disclosure(o.heading || "Read the text", `<p class="transcript">${markedText(o.text, hit, true)}</p>`) : "")
      : disclosure("See original records and sources", evidence(i));
    const identify = group
      ? roster(group, p)
      : (i.type === "photo" || groupPhotos.has(i.image)) && prints[i.image]?.kind === "Photograph"
        ? addButton("identify", "Identify someone in this photo", "pen")
        : "";
    const notes =
      s && ["membership-night", "service-officer"].includes(s.id)
        ? '<a class="control visit" href="/visit">Visit Post 165 today ' + next + "</a>"
        : "";
    return `<article class="${visual ? "bound spread-page" : "column"}">
      <div class="title-block"><p class="dateline">${esc(heading)}</p><h1>${esc(displayTitle(i))}</h1>${part}${actions(hit)}${lead ? body : ""}</div>
      ${visual ? `<div class="photos">${visual}${identify}</div>` : ""}
      <div class="reading">${lead ? "" : body}${nextAccount}${forward(i)}${notes}
      ${citations}${related(i)}</div></article>`;
  }
  function backBar() {
    const { parent, parentLabel } = history.state || {};
    const label = parent && parent !== "#history" ? parentLabel || "Back" : "Back to history";
    const back = icon("back") + esc(label);
    return `<div class="bound returns">
      ${parent ? `<button data-return>${back}</button>` : action("", back)}
      ${contributeButton()}</div>`;
  }
  const contextLabel = () =>
    ({
      photos: "Back to photos",
      find: "Back to results",
      places: "Back to map",
      stories: "Back to stories",
      decades: "Back to decades",
      chapters: "Back to chapters",
      person: "Back to person",
      place: "Back to place",
      chapter: "Back to chapter",
      source: current?.type === "photo" ? "Back to photo" : "Back to record",
      story: "Back to story",
      report: "Back to report",
    })[route.split("/")[0]] || "Back";
  const returnTargets = "#main a, #main button, #main select, #main summary, #main input";
  function savePosition() {
    if (!route) return saveHome();
    const active = document.activeElement;
    const focus = active?.matches(returnTargets) ? $$(returnTargets).indexOf(active) : null;
    const expanded = $$("#main details").map((d) => d.open);
    const shown = $("#history-list")?.childElementCount;
    history.replaceState({ ...history.state, y: scrollY, focus, expanded, shown }, "");
  }
  function visit(target, replace = false, turn = false) {
    const here = current?.address || location.hash || "#history";
    const context = { parent: here, parentLabel: contextLabel() };
    const address = routes.has(target) ? target : explore + target;
    const state = history.state || {};
    savePosition();
    if (turn && target === state.previous) return history.back();
    if (turn)
      history.pushState(
        {
          parent: state.parent,
          parentLabel: state.parentLabel,
          previous: here,
          depth: (state.depth || 1) + 1,
        },
        "",
        address,
      );
    else if (replace) history.replaceState({ parent: state.parent, parentLabel: state.parentLabel }, "", address);
    else history.pushState(context, "", address);
    render();
  }
  // Accept the existing links from About and the timeline, including the year
  // the timeline's search chooses after it finds no original documents.
  function incomingPath(hash) {
    if (hash === "#see-wall-stephens") {
      hash = "#see-wall-escort";
      history.replaceState(history.state, "", hash);
    }
    if (["#see-start", "#main-content", "#table-content"].includes(hash)) return "";
    if (hash === "#see-stories") return "stories";
    if (hash === "#see-map") return "places";
    if (hash.startsWith("#source-")) return "source/" + hash.slice(8);
    if (hash === "#years" || hash === "#years-find") return findPath("", "report");
    if (hash.startsWith("#years-")) return "report/" + hash.slice(7);
    if (hash.startsWith("#see-map-")) return "place/" + hash.slice(9);
    if (hash.startsWith("#see-")) return pathFor(hash.slice(5));
    return hash.replace(/^#history\/?/, "");
  }
  function render(restore = false, initial = false) {
    pendingList = null;
    $("#status").textContent = "";
    for (const dialog of $$("dialog[open]")) dialog.close();
    const address = routes.get(location.pathname);
    const [path, parameters] = (location.hash ? incomingPath(location.hash) : address || "").split("?");
    route = path;
    query = new URLSearchParams(parameters);
    current = data.get(route);
    // Resolve old bookmarks and the first selection from the home cards
    // without adding a second Back stop. Lists and searches stay local.
    if (current && current.address !== location.pathname) history.replaceState(history.state, "", current.address);
    const main = $("#main");
    if (!route) {
      showHome(restore && history.state, initial);
      document.title = homeTitle;
      return;
    }
    const content = current
      ? reader(current)
      : route === "find"
          ? find()
          : route === "decades"
            ? decades()
            : route === "places"
              ? mapPage()
              : ["photos", "stories", "chapters"].includes(route)
                ? book(route)
                : '<div class="column"><h1>We couldn’t find that page</h1>' + searchForm() + "</div>";
    main.innerHTML = backBar() + content;
    // Chapter HTML also contains links generated by the timeline. Keep
    // Open in new tab and Copy link on the same URL as the Share button.
    if (current?.c) {
      for (const link of $$('a[href^="#history/"]', main)) link.href = href(incomingPath(link.hash));
    }
    document.title = ($("h1")?.textContent || "History") + " · Post 165, Two Rivers";
    const state = restore && history.state;
    if (state?.expanded) $$("#main details").forEach((d, n) => (d.open = !!state.expanded[n]));
    const point = state && state.focus != null && $$(returnTargets)[state.focus];
    // Keep a fresh page's first Tab on the normal skip link, ahead of the site menu.
    if (!initial || point) (point || main).focus({ preventScroll: true });
    scrollTo(0, state?.y || 0);
    watchList();
  }
  // Give a dialog an ordinary Back stop. Its history entry holds no form content.
  let closingOverlay = false,
    dialogOrigin;
  function leaveOverlay() {
    if (!history.state?.overlay) return;
    closingOverlay = true;
    history.back();
  }
  function protectDialog(box) {
    // Sharing an enlarged record stacks the share sheet over the viewer.
    // Give both their own Back stop, including on phones.
    if (!box.open || history.state?.overlay === box.id) return;
    dialogOrigin = location.href;
    history.pushState({ ...history.state, overlay: box.id }, "");
    box.addEventListener("close", leaveOverlay, { once: true });
  }
  function restore() {
    if (closingOverlay) {
      closingOverlay = false;
      if (location.href === dialogOrigin) return;
    }
    const box = $("#sharebox[open], #enlarged[open]");
    if (box && location.href === dialogOrigin) {
      // Browser Back already left the overlay. Closing it must not navigate a second time.
      box.removeEventListener("close", leaveOverlay);
      return box.close();
    }
    if (history.state?.overlay) history.replaceState({ ...history.state, overlay: false }, "");
    render(true);
  }
  function enlarge(id, bounds) {
    zoom(id, current, bounds?.split(" ").map(Number));
    protectDialog($("#enlarged"));
  }
  root.addEventListener("click", async (e) => {
    const el = e.target.closest("a,button,.picture img");
    if (!el) return;
    const a = el.dataset;
    if (el.matches(".picture img"))
      return enlarge(el.dataset.print);
    if ("dismiss" in a) return el.closest("dialog").close();
    if ("share" in a) {
      await shareHistory((a.share ? data.get(a.share) : current).share);
      return protectDialog($("#sharebox"));
    }
    if ("showMatch" in a) {
      const hit = $(".transcript mark");
      hit.closest("details").open = true;
      hit.focus({ preventScroll: true });
      return hit.scrollIntoView({ block: "center" });
    }
    if ("zoom" in a) return enlarge(a.zoom, a.bounds);
    if ("return" in a) return history.go(-(history.state?.depth || 1));
    const target = el.getAttribute("href");
    const path = routes.get(target);
    if (
      (!path && !target?.startsWith("#history")) ||
      e.ctrlKey ||
      e.metaKey ||
      e.altKey ||
      e.shiftKey ||
      e.button
    )
      return;
    e.preventDefault();
    visit(target, false, !!el.closest(".turn") || !!(current?.p && path?.startsWith("person/")));
  });
  root.addEventListener("submit", (e) => {
    if (e.target.getAttribute("role") !== "search") return;
    e.preventDefault();
    const input = $("#look");
    const q = input.value.trim();
    if (!q) {
      input.focus();
      input.setCustomValidity("Enter a name, place, event or year.");
      input.reportValidity();
      return;
    }
    visit(href(findPath(q)));
  });
  root.addEventListener("input", (e) => {
    if (e.target.id === "look") e.target.setCustomValidity("");
  });
  root.addEventListener("change", (e) => {
    if (e.target.id === "photo-dates") {
      const value = e.target.value;
      visit(href("photos" + (value ? "?years=" + encodeURIComponent(value) : "")), true);
      $("#photo-dates").focus();
      $("#status").textContent = photoList(query).length + " photographs";
      return;
    }
    if (e.target.id !== "type") return;
    const { q, decade } = terms();
    visit(href(findPath(q, e.target.value, decade || "")), true);
    $("#type").focus();
  });
  window.addEventListener("pagehide", savePosition);
  window.addEventListener("popstate", restore);
  render(true, initial);
}
