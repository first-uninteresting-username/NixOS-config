// SPDX-FileCopyrightText: 2026 first-uninteresting-username
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Every internal link is relative, so a site works from disk and below any URL prefix.
import {posix} from "node:path";
import {fileURLToPath} from "node:url";
import site from "../site.json" with {type: "json"};

// A page ID is its Markdown path below docs/ without the extension.
const output = (id) => {
  if (!site.directoryUrls) return `${id}.html`;
  return id === "index" ? "index.html" : `${id}/index.html`;
};

export const assetHref = (from, asset) => posix.relative(posix.dirname(output(from)), asset);

export const pageHref = (from, to) => {
  const href = assetHref(from, output(to));
  return site.directoryUrls ? href.replace(/index\.html$/, "") || "./" : href;
};

// Points links between Markdown files at the rendered pages.
export const relativeLinks = ({fileURL}) => {
  const from = fileURLToPath(fileURL).split("/docs/").pop().replace(/\.md$/, "");
  return {
    name: "relative-links",
    element: {
      filter: ["a"],
      visit(node, ctx) {
        const match = /^(?![a-z]+:|\/|#)([^#]+)\.md(#.*)?$/.exec(node.properties.href ?? "");
        if (!match) return;
        const to = posix.join(posix.dirname(from), match[1]);
        ctx.setProperty(node, "href", pageHref(from, to) + (match[2] ?? ""));
      },
    },
  };
};
