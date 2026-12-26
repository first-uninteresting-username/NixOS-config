// SPDX-FileCopyrightText: 2026 first-uninteresting-username
//
// SPDX-License-Identifier: GPL-3.0-or-later
import {satteri} from "@astrojs/markdown-satteri";
import {defineConfig} from "astro/config";
import {relativeLinks} from "./src/links.mjs";
import site from "./site.json" with {type: "json"};

export default defineConfig({
  // node_modules is a read-only store path in the Nix build.
  cacheDir: "./.cache/astro",
  vite: {cacheDir: "./.cache/vite"},
  build: {
    format: site.directoryUrls ? "directory" : "file",
    // External stylesheets get root-relative URLs, which break pages opened from disk.
    inlineStylesheets: "always",
  },
  markdown: {
    processor: satteri({
      features: {smartPunctuation: false},
      hastPlugins: [relativeLinks],
    }),
    shikiConfig: {theme: "css-variables"},
  },
});
