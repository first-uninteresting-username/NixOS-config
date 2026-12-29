// SPDX-FileCopyrightText: 2026 first-uninteresting-username
//
// SPDX-License-Identifier: GPL-3.0-or-later
import {defineCollection} from "astro:content";
import {glob} from "astro/loaders";

export const collections = {
  docs: defineCollection({
    loader: glob({
      base: "./docs",
      pattern: "**/*.md",
      // The default ID is lowercase, but module names are not.
      generateId: ({entry}) => entry.replace(/\.md$/, ""),
    }),
  }),
};
