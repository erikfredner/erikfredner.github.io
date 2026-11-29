PANDOC := pandoc
SRC_DIR := src
OUT_DIR := docs
TEMPLATE := templates/base.html
BIBLIOGRAPHY := references.bib
CSL := vendor/csl/chicago-notes.csl
LUA_FILTER := filters/webp.lua
IMAGE_SIZE_FILTER := filters/image-size.lua
HERO_FILTER := filters/hero.lua
HERO_VIDEO_FILTER := filters/hero-video.lua
OG_IMAGE_FILTER := filters/og-image.lua
LISTS_FILTER := filters/inject-lists.lua
FIGURES_FILTER := filters/figures.lua
WRAP_LISTS_FILTER := filters/wrap-lists.lua
WRAP_TABLES_FILTER := filters/wrap-tables.lua
HANGING_LISTS_FILTER := filters/hanging-lists.lua
ABSOLUTIZE_FILTER := filters/absolutize.lua
CV_WEB_FILTER := filters/cv-web.lua
CV_PDF_FILTER := filters/cv-pdf.lua
ARTICLE_FILTER := filters/article.lua
AUTHOR := Erik Fredner

# 404.md is excluded from the generic rule: GitHub Pages serves docs/404.html in
# place of any unmatched path, at any depth, so it needs root-absolute asset
# paths rather than the relative ones every other top-level page gets.
SRC_MD := $(filter-out $(SRC_DIR)/404.md,$(wildcard $(SRC_DIR)/*.md))
HTML_OUT := $(patsubst $(SRC_DIR)/%.md,$(OUT_DIR)/%.html,$(SRC_MD))
NOTFOUND_SRC := $(SRC_DIR)/404.md
NOTFOUND_OUT := $(OUT_DIR)/404.html

# Blog
BUILD_DIR       := build
BLOG_SCRIPT     := scripts/build_blog.py
BLOG_SRC_DIR    := $(SRC_DIR)/blog
BLOG_OUT_DIR    := $(OUT_DIR)/blog
SITE_URL        := https://fredner.org
BLOG_INDEX_MD   := $(BUILD_DIR)/blog-index.md
BLOG_FEED_XML   := $(BUILD_DIR)/feed.xml
BLOG_INDEX_HTML := $(OUT_DIR)/blog.html
FEED_OUT        := $(OUT_DIR)/feed.xml
# Committed manifest of per-post publication/modification timestamps. This is
# the source of truth for post dates; frontmatter `date:` is an optional
# override. Deleting it re-stamps every published post to "now".
BLOG_MANIFEST   := $(BLOG_SRC_DIR)/timestamps.json
BLOG_META_DIR   := $(BUILD_DIR)/meta
BLOG_FRAG_DIR   := $(BUILD_DIR)/feed
# The resolved post list: the actual input to the feed stage, and the only
# generated artifact that carries the `updated` timestamps.
BLOG_POSTS_JSON := $(BUILD_DIR)/posts.json
BLOG_TAGS_MD    := $(BUILD_DIR)/tags-index.md
TAGS_OUT_DIR    := $(OUT_DIR)/tags
TAGS_INDEX_HTML := $(OUT_DIR)/tags.html
SITEMAP_SCRIPT  := scripts/build_sitemap.py
SERVE_SCRIPT    := scripts/serve.py
CHECK_SCRIPT    := scripts/check_site.py
SERVE_PORT      := 8000
SITEMAP_OUT     := $(OUT_DIR)/sitemap.xml
ROBOTS_SRC      := robots.txt
ROBOTS_OUT      := $(OUT_DIR)/robots.txt

# ---------------------------------------------------------------------------
# Shared pandoc invocations
#
# Five rules below call pandoc, and they used to restate the same flags each
# time. FILTER ORDER IS LOAD-BEARING and documented in each filter's header:
# hero first (so the image it inserts gets every later image filter),
# image-size before webp (so it reads the file actually in src/images/), webp
# before og-image and hero-video (so both see the rewritten src), inject-lists
# before pandoc-crossref (which renders the placeholders), wrap-lists
# before figures (wrap-lists strips crossref's bare "Figure N:" prefix for the
# list of figures, and figures then wraps that prefix in a span), and wrap-lists
# before wrap-tables (so wrap-lists' Table walker still sees real Tables), and
# cv-web first among the content filters (it strips the PDF-only markup in
# src/cv.md before anything else sees it), and
# hanging-lists last (it turns bullet lists into raw <ul>/<li> tags, which no
# earlier filter should have to look through).
# Keeping that sequence in one place is the point of these variables — spelled
# out per rule, one copy inevitably drifted from the others.
#
# Metadata order does not matter to pandoc (it is a map), so the --metadata
# flags are grouped for readability rather than sequence.

IMAGE_FILTER_OPTS := --lua-filter=$(HERO_FILTER) --lua-filter=$(IMAGE_SIZE_FILTER) --lua-filter=$(LUA_FILTER)
# Site pages only, never the feed fragments: hero-video turns a video hero's
# linked poster into a <video>, which feed readers mostly strip.
# article.lua builds the article box, the abstract-derived description, and the
# Scholar tags (see the filter's header).
PAGE_FILTER_OPTS := --lua-filter=$(OG_IMAGE_FILTER) --lua-filter=$(HERO_VIDEO_FILTER) --lua-filter=$(ARTICLE_FILTER)
CONTENT_FILTERS  := --lua-filter=$(CV_WEB_FILTER) \
                    --lua-filter=$(LISTS_FILTER) \
                    --filter pandoc-crossref \
                    --lua-filter=$(WRAP_LISTS_FILTER) \
                    --lua-filter=$(FIGURES_FILTER) \
                    --lua-filter=$(WRAP_TABLES_FILTER) \
                    --lua-filter=$(HANGING_LISTS_FILTER)
CITEPROC_OPTS    := --citeproc --bibliography=$(BIBLIOGRAPHY) --csl=$(CSL)
COMMON_META      := --metadata site-url="$(SITE_URL)" \
                    --metadata link-citations=false

# Prerequisites matching the option groups above, so adding a filter means
# touching one list rather than three. Deliberately split: the feed fragments
# are rendered without $(TEMPLATE), and listing it there would rebuild every
# fragment whenever the template changed, for no difference in output.
CONTENT_DEPS := $(BIBLIOGRAPHY) $(CSL) $(CV_WEB_FILTER) $(HERO_FILTER) $(IMAGE_SIZE_FILTER) $(LUA_FILTER) $(LISTS_FILTER) \
                $(FIGURES_FILTER) $(WRAP_LISTS_FILTER) $(WRAP_TABLES_FILTER) $(HANGING_LISTS_FILTER)
PAGE_DEPS    := $(TEMPLATE) $(OG_IMAGE_FILTER) $(HERO_VIDEO_FILTER) $(ARTICLE_FILTER) $(CONTENT_DEPS)

# Pages built from markdown this repo *generates* (the blog index and the tag
# pages): no --section-divs, no crossref, no citeproc, no site-url. The markup
# is emitted as raw HTML by scripts/build_blog.py, so there is nothing for the
# content filters to do. All of them live under the Blog nav item.
PANDOC_GENERATED := $(PANDOC) --standalone --template=$(TEMPLATE) \
                    $(IMAGE_FILTER_OPTS) \
                    --metadata nav-blog=true

BLOG_SRC_MD := $(wildcard $(BLOG_SRC_DIR)/*.md)
# Filter drafts at eval time: include only files that do NOT contain 'draft: true'
BLOG_PUBLISHED_SRC := $(shell for f in $(BLOG_SRC_MD); do \
  grep -q '^draft: true' "$$f" 2>/dev/null || echo "$$f"; \
done)
BLOG_HTML_OUT := $(patsubst $(BLOG_SRC_DIR)/%.md,$(BLOG_OUT_DIR)/%.html,$(BLOG_PUBLISHED_SRC))
BLOG_META_OUT := $(patsubst $(BLOG_SRC_DIR)/%.md,$(BLOG_META_DIR)/%.yaml,$(BLOG_PUBLISHED_SRC))
BLOG_FRAG_OUT := $(patsubst $(BLOG_SRC_DIR)/%.md,$(BLOG_FRAG_DIR)/%.html,$(BLOG_PUBLISHED_SRC))

# Image assets
IMG_SRC_DIR := $(SRC_DIR)/images
IMG_OUT_DIR := $(OUT_DIR)/images

# Raster sources are converted to WebP (one rule per extension below, since a
# pattern rule matches only one suffix); .webp, .svg, and .mp4 (video heroes,
# see filters/hero.lua) are copied through.
# IMG_EXTS is the union, and is also what `prune-images` walks.
IMG_RASTER_EXTS := jpg jpeg png
IMG_COPY_EXTS   := webp svg mp4
IMG_EXTS        := $(IMG_RASTER_EXTS) $(IMG_COPY_EXTS)

IMG_RASTER_SRC := $(foreach e,$(IMG_RASTER_EXTS),$(wildcard $(IMG_SRC_DIR)/*.$(e)))
IMG_COPY_SRC   := $(foreach e,$(IMG_COPY_EXTS),$(wildcard $(IMG_SRC_DIR)/*.$(e)))

# $(basename) strips the extension, so every raster source lands on the same
# .webp target the pattern rules produce.
IMAGES_OUT := $(patsubst $(IMG_SRC_DIR)/%,$(IMG_OUT_DIR)/%,\
                $(addsuffix .webp,$(basename $(IMG_RASTER_SRC))) $(IMG_COPY_SRC))

# Slide decks
SLIDES_SRC_DIR := slides
SLIDES_OUT_DIR := $(OUT_DIR)/slides
SLIDES_SRC := $(wildcard $(SLIDES_SRC_DIR)/*.html)
SLIDES_OUT := $(patsubst $(SLIDES_SRC_DIR)/%,$(SLIDES_OUT_DIR)/%,$(SLIDES_SRC))

# Site script (was inline in the template; a file so the CSP needs no hash)
SCRIPT_SRC := js/site.js
SCRIPT_OUT := $(OUT_DIR)/site.js

# Stylesheet
STYLE_SRC := css/style.css
STYLE_OUT := $(OUT_DIR)/style.css

# Subset webfonts (built by `make fonts`, committed to the repo)
FONT_SCRIPT  := scripts/build_fonts.py
FONT_SRC_DIR := fonts
FONT_OUT_DIR := $(OUT_DIR)/fonts
# The OFL requires the license to travel with the fonts, so the LICENSE-*
# file that build_fonts.py pulls down is served alongside them.
FONT_SRC     := $(wildcard $(FONT_SRC_DIR)/*.woff2) $(wildcard $(FONT_SRC_DIR)/LICENSE-*)
FONT_OUT     := $(patsubst $(FONT_SRC_DIR)/%,$(FONT_OUT_DIR)/%,$(FONT_SRC))

# Vendored CSL from citation-style-language/styles (used by `make update-csl`).
CSL_DIR          := vendor/csl
CSL_UPSTREAM_URL := https://raw.githubusercontent.com/citation-style-language/styles/master/chicago-notes.csl
# Local-only stamp (gitignored) recording the last successful upstream refresh.
CSL_STAMP := $(CSL_DIR)/.csl-updated

# GitHub Pages config files
CNAME_SRC := CNAME
CNAME_OUT := $(OUT_DIR)/CNAME
NOJEKYLL_OUT := $(OUT_DIR)/.nojekyll

# Favicon. Lives at the repo root rather than src/images/ so that `prune-images`
# (which deletes anything no .md references) leaves it alone and it lands at the
# site root instead of under /images/.
FAVICON_SRC := favicon.svg
FAVICON_OUT := $(OUT_DIR)/favicon.svg

# PDF CVs. src/cv.md is the single source: it builds docs/cv.html through the
# ordinary page rule, and both PDFs through templates/cv.latex and
# filters/cv-pdf.lua. The short PDF keeps the URL the standalone LaTeX CV had
# (fredner.org/cv/cv.pdf); src/cv/index.html redirects /cv/ to it.
CV_SRC          := $(SRC_DIR)/cv.md
CV_LATEX        := templates/cv.latex
CV_STAMP_SCRIPT := scripts/cv_stamp.py
# Committed date stamp for the PDFs' header (see scripts/cv_stamp.py).
CV_STAMP        := $(SRC_DIR)/cv/stamp.json
CV_BUILD_DIR    := $(BUILD_DIR)/cv
CV_OUT_DIR      := $(OUT_DIR)/cv
CV_SHORT_PDF    := $(CV_OUT_DIR)/cv.pdf
CV_FULL_PDF     := $(CV_OUT_DIR)/cv-full.pdf
CV_INDEX_SRC    := $(SRC_DIR)/cv/index.html
CV_INDEX_OUT    := $(CV_OUT_DIR)/index.html
CV_DEPS         := $(CV_SRC) $(CV_STAMP) $(CV_LATEX) $(CV_PDF_FILTER)

# Articles: pages whose frontmatter has `article:` (see filters/article.lua).
# Each gets docs/<stem>.bib and .ris; each that holds its full text (no
# `full-text: false`) also gets docs/<stem>.pdf, built with pandoc's own LaTeX
# template (tagged PDF/UA-2) through pdfLaTeX. SVG figures are converted to PDF
# first, since pdfLaTeX cannot read SVG. Like the CV, each PDF's internal date
# comes from a committed stamp re-dated only when the source changes, so the
# PDFs are byte-reproducible.
CITE_SCRIPT       := scripts/build_citations.py
SVG2PDF_SCRIPT    := scripts/svg2pdf.py
ARTICLE_SRC       := $(shell grep -l '^article:' $(SRC_MD))
MANUSCRIPT_SRC    := $(shell for f in $(ARTICLE_SRC); do grep -q '^  full-text: false' "$$f" || echo "$$f"; done)
ARTICLE_CITE_OUT  := $(patsubst $(SRC_DIR)/%.md,$(OUT_DIR)/%.bib,$(ARTICLE_SRC)) \
                     $(patsubst $(SRC_DIR)/%.md,$(OUT_DIR)/%.ris,$(ARTICLE_SRC))
ARTICLE_PDF_OUT   := $(patsubst $(SRC_DIR)/%.md,$(OUT_DIR)/%.pdf,$(MANUSCRIPT_SRC))
ARTICLE_BUILD_DIR := $(BUILD_DIR)/article
ARTICLE_STAMP_DIR := $(SRC_DIR)/article-stamps
ARTICLE_PDF_HEADER := templates/article-pdf.tex
ARTICLE_FIGS      := $(patsubst $(IMG_SRC_DIR)/%.svg,$(ARTICLE_BUILD_DIR)/figs/%.pdf,$(wildcard $(IMG_SRC_DIR)/*.svg))
# Homebrew's lib dir, where cairosvg finds libcairo on macOS.
HOMEBREW_LIB      := $(shell brew --prefix 2>/dev/null)/lib
ARTICLE_PDF_OPTS  := --variable documentclass=article \
                     --variable fontsize=12pt \
                     --variable papersize=letter \
                     --variable geometry=margin=1in \
                     --variable fontfamily=ebgaramond \
                     --variable lang=en-US \
                     --variable pdfstandard=ua-2 \
                     --include-in-header=$(ARTICLE_PDF_HEADER)

# Redirects for retired top-level pages: src/redirects/<name>.html is a bare
# meta-refresh copied to docs/<name>.html, so an old URL keeps working after
# its page is gone (research.html -> the CV's Works in Progress). Kept by
# pages-prune, skipped by the sitemap and by check_site's page checks.
REDIRECT_SRC := $(wildcard $(SRC_DIR)/redirects/*.html)
REDIRECT_OUT := $(patsubst $(SRC_DIR)/redirects/%,$(OUT_DIR)/%,$(REDIRECT_SRC))

all: csl-autoupdate $(HTML_OUT) $(REDIRECT_OUT) articles pages-prune $(NOTFOUND_OUT) $(IMAGES_OUT) images-prune $(SLIDES_OUT) $(STYLE_OUT) $(SCRIPT_OUT) $(FONT_OUT) fonts-prune $(CNAME_OUT) $(NOJEKYLL_OUT) $(FAVICON_OUT) $(ROBOTS_OUT) cv blog tags sitemap

# Refresh the vendored CSL from upstream if it hasn't been pulled in the
# last 30 days. Runs automatically as part of `make`. Failures (e.g. offline)
# are non-fatal: the build continues with the existing vendored copy.
.PHONY: csl-autoupdate
csl-autoupdate:
	@if [ -z "$$(find $(CSL_STAMP) -mtime -30 2>/dev/null)" ]; then \
	  echo "CSL not refreshed in 30+ days; checking upstream..."; \
	  if $(MAKE) --no-print-directory update-csl; then touch $(CSL_STAMP); \
	  else echo "warning: CSL auto-update failed (offline?); using existing vendored copy."; fi; \
	fi

# --toc-depth applies only when --toc is also passed, so it is harmless on the
# pages that do not ask for a table of contents.
$(OUT_DIR)/%.html: $(SRC_DIR)/%.md $(PAGE_DEPS) | $(OUT_DIR)
	TOC_ARG=$$(grep -m1 '^toc: true' $< > /dev/null 2>&1 && echo '--toc' || echo ''); \
	$(PANDOC) --standalone $$TOC_ARG --toc-depth=2 --template=$(TEMPLATE) \
	  --section-divs \
	  $(IMAGE_FILTER_OPTS) \
	  $(COMMON_META) \
	  --metadata nav-$*=true \
	  --metadata canonical="$(SITE_URL)/$(if $(filter index,$*),,$*.html)" \
	  $(PAGE_FILTER_OPTS) \
	  $(CONTENT_FILTERS) \
	  $(CITEPROC_OPTS) \
	  -o $@ $<

# The 404 page. `pathprefix=/` because GitHub Pages serves this file for an
# unmatched path at any depth (/a/b/c), where relative asset and nav links would
# resolve against /a/b/ and break. No canonical: it is not a real page.
$(NOTFOUND_OUT): $(NOTFOUND_SRC) $(TEMPLATE) $(HERO_FILTER) $(IMAGE_SIZE_FILTER) $(LUA_FILTER) | $(OUT_DIR)
	$(PANDOC) --standalone --template=$(TEMPLATE) \
	  --section-divs \
	  $(IMAGE_FILTER_OPTS) \
	  --metadata site-url="$(SITE_URL)" \
	  --metadata pathprefix="/" \
	  -o $@ $<

$(REDIRECT_OUT): $(OUT_DIR)/%.html: $(SRC_DIR)/redirects/%.html | $(OUT_DIR)
	cp $< $@

# Article citation files and PDFs (`make articles`, and part of `make`).
.PHONY: articles
articles: $(ARTICLE_CITE_OUT) $(ARTICLE_PDF_OUT)

# One run writes both files; a multi-target pattern rule tells Make so.
$(OUT_DIR)/%.bib $(OUT_DIR)/%.ris: $(SRC_DIR)/%.md $(CITE_SCRIPT) | $(OUT_DIR)
	uv run --quiet $(CITE_SCRIPT) $< $(OUT_DIR)

$(ARTICLE_BUILD_DIR)/figs: | $(BUILD_DIR)
	mkdir -p $@

$(ARTICLE_FIGS): $(ARTICLE_BUILD_DIR)/figs/%.pdf: $(IMG_SRC_DIR)/%.svg $(SVG2PDF_SCRIPT) | $(ARTICLE_BUILD_DIR)/figs
	DYLD_FALLBACK_LIBRARY_PATH=$(HOMEBREW_LIB) uv run --quiet $(SVG2PDF_SCRIPT) $< $@

# Re-dated only when the source's content changes (scripts/cv_stamp.py).
$(ARTICLE_STAMP_DIR)/%.json: $(SRC_DIR)/%.md $(CV_STAMP_SCRIPT)
	uv run --quiet $(CV_STAMP_SCRIPT) $< $@

# article.lua runs after citeproc here, so it can turn the plain-text URLs
# citeproc emits into breakable \url links (see the filter).
# latexmk runs in build/article/, where article.lua points SVG figures at
# figs/ and other images back at src/images/. -usepretex pins the UUID tagpdf
# gives its structure namespace (see templates/cv.latex), since pandoc's
# template offers no hook before \DocumentMetadata.
$(ARTICLE_PDF_OUT): $(OUT_DIR)/%.pdf: $(SRC_DIR)/%.md $(ARTICLE_STAMP_DIR)/%.json $(ARTICLE_FIGS) \
                    $(ARTICLE_FILTER) $(ARTICLE_PDF_HEADER) $(BIBLIOGRAPHY) $(CSL) | $(ARTICLE_BUILD_DIR)/figs
	$(PANDOC) $< --to latex --standalone $(ARTICLE_PDF_OPTS) \
	  $(COMMON_META) \
	  --filter pandoc-crossref \
	  $(CITEPROC_OPTS) \
	  --lua-filter=$(ARTICLE_FILTER) \
	  -o $(ARTICLE_BUILD_DIR)/$*.tex
	cd $(ARTICLE_BUILD_DIR) && \
	  SOURCE_DATE_EPOCH=$$(uv run --quiet $(CURDIR)/$(CV_STAMP_SCRIPT) $(CURDIR)/$< $(CURDIR)/$(ARTICLE_STAMP_DIR)/$*.json --epoch) \
	  FORCE_SOURCE_DATE=1 \
	  latexmk -pdf -quiet -interaction=nonstopmode -halt-on-error -usepretex='\pdfsetrandomseed 1' $*.tex > /dev/null
	cp $(ARTICLE_BUILD_DIR)/$*.pdf $@
	@printf '%s: %s pages, %s over/underfull boxes\n' $@ \
	  "$$(grep -oE 'Output written.*\(([0-9]+) pages?' $(ARTICLE_BUILD_DIR)/$*.log | grep -oE '[0-9]+ pages?' | tr -dc 0-9)" \
	  "$$(grep -cE 'Overfull|Underfull' $(ARTICLE_BUILD_DIR)/$*.log || true)"

# Delete top-level docs/*.html pages whose src/*.md is gone. Mirrors blog-prune:
# docs/ is the deploy target, so without this a deleted page stays committed,
# stays served, and stays in sitemap.xml (which enumerates docs/*.html). The
# keep list adds the pages not built from src/*.md: 404, the blog index, and the
# tag index.
pages-prune: | $(OUT_DIR)
	@keep=" $(notdir $(HTML_OUT) $(REDIRECT_OUT) $(NOTFOUND_OUT) $(BLOG_INDEX_HTML) $(TAGS_INDEX_HTML) $(ARTICLE_CITE_OUT) $(ARTICLE_PDF_OUT)) "; \
	for f in $(OUT_DIR)/*.html $(OUT_DIR)/*.pdf $(OUT_DIR)/*.bib $(OUT_DIR)/*.ris; do \
	  [ -e "$$f" ] || continue; \
	  case "$$keep" in \
	    *" $$(basename "$$f") "*) ;; \
	    *) echo "Pages: pruning stale $$f"; rm -f "$$f";; \
	  esac; \
	done

# Ensure base output dir exists
$(OUT_DIR):
	mkdir -p $(OUT_DIR)

# Image output dir
$(IMG_OUT_DIR): | $(OUT_DIR)
	mkdir -p $(IMG_OUT_DIR)

# Convert JPG/JPEG/PNG to WebP
$(IMG_OUT_DIR)/%.webp: $(IMG_SRC_DIR)/%.jpg | $(IMG_OUT_DIR)
	cwebp -quiet $< -o $@

$(IMG_OUT_DIR)/%.webp: $(IMG_SRC_DIR)/%.jpeg | $(IMG_OUT_DIR)
	cwebp -quiet $< -o $@

$(IMG_OUT_DIR)/%.webp: $(IMG_SRC_DIR)/%.png | $(IMG_OUT_DIR)
	cwebp -quiet $< -o $@

# Copy existing WebP files unchanged
$(IMG_OUT_DIR)/%.webp: $(IMG_SRC_DIR)/%.webp | $(IMG_OUT_DIR)
	cp $< $@

# Copy SVG files unchanged
$(IMG_OUT_DIR)/%.svg: $(IMG_SRC_DIR)/%.svg | $(IMG_OUT_DIR)
	cp $< $@

# Copy MP4 files unchanged
$(IMG_OUT_DIR)/%.mp4: $(IMG_SRC_DIR)/%.mp4 | $(IMG_OUT_DIR)
	cp $< $@

# Slide output dir
$(SLIDES_OUT_DIR): | $(OUT_DIR)
	mkdir -p $(SLIDES_OUT_DIR)

# Copy each slide deck
$(SLIDES_OUT_DIR)/%: $(SLIDES_SRC_DIR)/% | $(SLIDES_OUT_DIR)
	cp $< $@

# Copy the stylesheet with its comments stripped. They are two-thirds of the
# file's gzipped weight (~10 KB down to ~3.4 KB) and it is render-blocking;
# the source keeps them. No minifier — whitespace is left as is, since it
# gzips to almost nothing.
$(STYLE_OUT): $(STYLE_SRC) | $(OUT_DIR)
	perl -0777 -pe 's{/\*.*?\*/}{}gs; s/[ \t]+\n/\n/g; s/\n\s*\n+/\n/g' $< > $@

# Font output dir
$(FONT_OUT_DIR): | $(OUT_DIR)
	mkdir -p $(FONT_OUT_DIR)

# Copy each subset webfont and its license
$(FONT_OUT_DIR)/%: $(FONT_SRC_DIR)/% | $(FONT_OUT_DIR)
	cp $< $@

# Drop anything in docs/fonts/ that fonts/ no longer accounts for. Mirrors
# images-prune: docs/ is the deploy target, so a face retired from fonts/ (the
# Source families were replaced by EB Garamond this way) would otherwise stay
# committed and served indefinitely.
fonts-prune: | $(FONT_OUT_DIR)
	@keep=" $(notdir $(FONT_OUT)) "; \
	for f in $(FONT_OUT_DIR)/*; do \
	  [ -e "$$f" ] || continue; \
	  case "$$keep" in \
	    *" $$(basename "$$f") "*) ;; \
	    *) echo "Fonts: pruning stale $$f"; rm -f "$$f";; \
	  esac; \
	done

# Re-download and re-subset EB Garamond from google/fonts.
# Deliberately NOT a prerequisite of `all`: it needs network access and its
# output is committed, so run it on purpose and review the diff. If the upstream
# metrics change, re-derive the fallback overrides in css/style.css.
fonts:
	uv run $(FONT_SCRIPT) --out-dir $(FONT_SRC_DIR)
	@echo "Fonts rebuilt. Review with: git diff --stat $(FONT_SRC_DIR)"

# Copy CNAME for GitHub Pages custom domain
$(CNAME_OUT): $(CNAME_SRC) | $(OUT_DIR)
	cp $< $@

# Create .nojekyll to disable Jekyll processing
$(NOJEKYLL_OUT): | $(OUT_DIR)
	touch $@

# Copy the site script to the site root
$(SCRIPT_OUT): $(SCRIPT_SRC) | $(OUT_DIR)
	cp $< $@

# Copy the favicon to the site root
$(FAVICON_OUT): $(FAVICON_SRC) | $(OUT_DIR)
	cp $< $@

# PDF CVs: `make cv`, and part of `make`.
.PHONY: cv
cv: $(CV_SHORT_PDF) $(CV_FULL_PDF) $(CV_INDEX_OUT)

# Re-dates the PDFs only when src/cv.md's content changes; the script touches
# an unchanged stamp so this rule does not rerun on every build.
$(CV_STAMP): $(CV_SRC) $(CV_STAMP_SCRIPT)
	uv run --quiet $(CV_STAMP_SCRIPT) $(CV_SRC) $@

$(CV_BUILD_DIR) $(CV_OUT_DIR): | $(OUT_DIR)
	mkdir -p $@

# One rule per variant (short -> cv.pdf, full -> cv-full.pdf). SOURCE_DATE_EPOCH
# with FORCE_SOURCE_DATE=1 pins \today and every date pdfTeX writes, so the
# PDFs are byte-reproducible like the rest of docs/. latexmk runs pdflatex until
# hyperref anchors and the tag structure settle; its log stays in build/cv/.
define CV_PDF_RULE
$(2): $$(CV_DEPS) | $$(CV_BUILD_DIR) $$(CV_OUT_DIR)
	$$(PANDOC) $$(CV_SRC) --to latex --standalone --template=$$(CV_LATEX) \
	  --metadata site-url="$$(SITE_URL)" \
	  --metadata cv-variant=$(1) \
	  --lua-filter=$$(CV_PDF_FILTER) \
	  -o $$(CV_BUILD_DIR)/cv-$(1).tex
	cd $$(CV_BUILD_DIR) && \
	  SOURCE_DATE_EPOCH=$$$$(uv run --quiet $$(CURDIR)/$$(CV_STAMP_SCRIPT) $$(CURDIR)/$$(CV_SRC) $$(CURDIR)/$$(CV_STAMP) --epoch) \
	  FORCE_SOURCE_DATE=1 \
	  latexmk -pdf -quiet -interaction=nonstopmode -halt-on-error cv-$(1).tex > /dev/null
	cp $$(CV_BUILD_DIR)/cv-$(1).pdf $$@
	@printf '%s: %s pages, %s over/underfull boxes\n' $$@ \
	  "$$$$(grep -oE 'Output written.*\(([0-9]+) pages?' $$(CV_BUILD_DIR)/cv-$(1).log | grep -oE '[0-9]+ pages?' | tr -dc 0-9)" \
	  "$$$$(grep -cE 'Overfull|Underfull' $$(CV_BUILD_DIR)/cv-$(1).log || true)"
endef
$(eval $(call CV_PDF_RULE,short,$(CV_SHORT_PDF)))
$(eval $(call CV_PDF_RULE,full,$(CV_FULL_PDF)))

$(CV_INDEX_OUT): $(CV_INDEX_SRC) | $(CV_OUT_DIR)
	cp $< $@

# Delete images in src/images/ that are not referenced in any .md, then drop the
# built copies that just lost their source.
#
# The second step is a recursive $(MAKE) rather than an inline loop because
# $(IMAGES_OUT) is expanded from a wildcard at parse time — in this instance it
# still names the files deleted a moment ago. A fresh Make re-globs src/images/
# and so computes the keep list from what actually survived.
prune-images:
	@for img in $(foreach e,$(IMG_EXTS),$(IMG_SRC_DIR)/*.$(e)); do \
	  [ -e "$$img" ] || continue; \
	  base=$$(basename "$$img"); \
	  stem=$${base%.*}; \
	  if ! grep -qr "images/$$base\|images/$$stem\." $(SRC_DIR)/*.md $(BLOG_SRC_DIR)/*.md 2>/dev/null; then \
	    echo "Removing unused image: $$img"; \
	    rm "$$img"; \
	  fi; \
	done
	@$(MAKE) --no-print-directory images-prune

# Delete anything in docs/images/ that no source in src/images/ accounts for.
# Mirrors blog-prune, and for the same reason: docs/ is the deploy target, so a
# built image whose source is gone stays committed and stays served. This ran
# only by hand before, which is how the src/ and docs/ sides could disagree.
#
# The glob is not restricted to image extensions — anything that finds its way
# into docs/images/ without a source has no business being published.
images-prune: | $(IMG_OUT_DIR)
	@keep=" $(notdir $(IMAGES_OUT)) "; \
	for f in $(IMG_OUT_DIR)/*; do \
	  [ -e "$$f" ] || continue; \
	  case "$$keep" in \
	    *" $$(basename "$$f") "*) ;; \
	    *) echo "Images: pruning stale $$f"; rm -f "$$f";; \
	  esac; \
	done

# Blog targets
blog: $(BLOG_INDEX_HTML) $(FEED_OUT) $(BLOG_HTML_OUT) blog-prune

# Delete built pages for posts that no longer exist or have become drafts.
# Without this a deleted or newly-drafted post keeps serving from docs/ (this
# has happened before: docs/blog/chronicling-freqs.html had to be removed by
# hand) and sitemap.xml, which enumerates docs/blog/*.html, would still list it.
blog-prune: | $(BLOG_OUT_DIR)
	@keep=" $(notdir $(BLOG_HTML_OUT)) "; \
	for f in $(BLOG_OUT_DIR)/*.html; do \
	  [ -e "$$f" ] || continue; \
	  case "$$keep" in \
	    *" $$(basename "$$f") "*) ;; \
	    *) echo "Blog: pruning stale $$f"; rm -f "$$f";; \
	  esac; \
	done

# One script run produces blog-index.md, meta/*.yaml, tags/*.md, tags-index.md,
# posts.json, and (re)writes the committed timestamps.json.
#
# $(BLOG_SRC_DIR) is a prerequisite alongside the file list because *deleting* a
# post changes only the directory's mtime — the wildcard simply stops mentioning
# it, and blog-index.md still looks newer than every remaining source, so the
# stale entry would survive in timestamps.json and the feed. The script writes
# only files whose content actually changed, so watching the directory does not
# cascade a full rebuild on every run.
#
# $(BLOG_MANIFEST) is a prerequisite too: it is the source of truth for post
# dates and is meant to be correctable by hand (e.g. to undo an `updated` bump
# caused by a metadata-only edit). Without it, a hand-edited date is silently
# ignored until something else forces a rerun. The script writes the manifest
# only when its content changes, so this converges rather than looping.
$(BLOG_INDEX_MD): $(BLOG_SRC_MD) $(BLOG_SRC_DIR) $(BLOG_MANIFEST) $(BLOG_SCRIPT) | $(BUILD_DIR)
	uv run $(BLOG_SCRIPT) --stage meta \
	  --src-dir $(BLOG_SRC_DIR) --build-dir $(BUILD_DIR) \
	  --site-url $(SITE_URL) --manifest $(BLOG_MANIFEST)

# The per-post metadata files and posts.json are co-products of the rule above,
# not separately buildable. The empty recipes tell Make they are up to date once
# it has run.
$(BLOG_META_OUT): $(BLOG_META_DIR)/%.yaml: $(BLOG_INDEX_MD) ;
$(BLOG_POSTS_JSON): $(BLOG_INDEX_MD) ;

$(BLOG_INDEX_HTML): $(BLOG_INDEX_MD) $(TEMPLATE) $(HERO_FILTER) $(IMAGE_SIZE_FILTER) $(LUA_FILTER) | $(OUT_DIR)
	$(PANDOC_GENERATED) \
	  --metadata canonical="$(SITE_URL)/blog.html" \
	  -o $@ $<

$(FEED_OUT): $(BLOG_FEED_XML) | $(OUT_DIR)
	cp $< $@

# The feed embeds each post's rendered HTML, so it must run after the fragments.
#
# $(BLOG_POSTS_JSON), not $(BLOG_INDEX_MD), is the prerequisite that tracks
# content: posts.json is what the feed stage reads, and it is the only generated
# file carrying the `updated` timestamps. blog-index.md holds just the published
# dates, and build_blog.py leaves an unchanged file's mtime alone (see
# write_if_changed), so correcting an `updated` by hand in the manifest — the
# documented fix for a metadata-only edit bumping it — moved posts.json and the
# post pages but never any prerequisite of this rule. docs/feed.xml then kept
# serving the superseded timestamps, which is how the committed feed came to
# disagree with both the manifest and the post pages built from it.
$(BLOG_FEED_XML): $(BLOG_POSTS_JSON) $(BLOG_FRAG_OUT) $(BLOG_SCRIPT)
	uv run $(BLOG_SCRIPT) --stage feed \
	  --build-dir $(BUILD_DIR) --site-url $(SITE_URL) --author "$(AUTHOR)"

$(BLOG_FRAG_DIR): | $(BUILD_DIR)
	mkdir -p $(BLOG_FRAG_DIR)

# Template-less HTML fragments for the Atom <content> element. absolutize.lua
# rewrites relative links and images against the post's own URL, since a feed
# entry is read outside the page it came from.
$(BLOG_FRAG_OUT): $(BLOG_FRAG_DIR)/%.html: $(BLOG_SRC_DIR)/%.md $(CONTENT_DEPS) $(ABSOLUTIZE_FILTER) | $(BLOG_FRAG_DIR)
	$(PANDOC) --to html5 --id-prefix="$*-" \
	  $(IMAGE_FILTER_OPTS) \
	  $(COMMON_META) \
	  --metadata post-url="$(SITE_URL)/blog/$*.html" \
	  $(CONTENT_FILTERS) \
	  $(CITEPROC_OPTS) \
	  --lua-filter=$(ABSOLUTIZE_FILTER) \
	  -o $@ $<

$(BLOG_OUT_DIR): | $(OUT_DIR)
	mkdir -p $(BLOG_OUT_DIR)

# Static pattern rule: explicit targets prevent ambiguity with the generic docs/%.html rule
$(BLOG_HTML_OUT): $(BLOG_OUT_DIR)/%.html: $(BLOG_SRC_DIR)/%.md $(BLOG_META_DIR)/%.yaml $(PAGE_DEPS) | $(BLOG_OUT_DIR)
	$(PANDOC) --standalone --template=$(TEMPLATE) \
	  --section-divs \
	  $(IMAGE_FILTER_OPTS) \
	  $(COMMON_META) \
	  --metadata pathprefix="../" \
	  --metadata nav-blog=true \
	  --metadata-file=$(BLOG_META_DIR)/$*.yaml \
	  $(PAGE_FILTER_OPTS) \
	  $(CONTENT_FILTERS) \
	  $(CITEPROC_OPTS) \
	  -o $@ $<

# Tag pages. The tag set is not knowable at Make parse time, so this is phony
# and wipes docs/tags/ first — that is what removes pages for tags no longer in
# use. Pandoc is deterministic, so unconditional regeneration still leaves
# `git status` clean. Skipped entirely when no post carries a tag.
tags: $(BLOG_INDEX_MD) $(TEMPLATE) $(HERO_FILTER) $(IMAGE_SIZE_FILTER) $(LUA_FILTER) | $(OUT_DIR)
	@rm -rf $(TAGS_OUT_DIR) $(TAGS_INDEX_HTML)
	@if [ -f $(BLOG_TAGS_MD) ]; then \
	  mkdir -p $(TAGS_OUT_DIR); \
	  for f in $(BUILD_DIR)/tags/*.md; do \
	    slug=$$(basename "$$f" .md); \
	    $(PANDOC_GENERATED) \
	      --metadata pathprefix="../" \
	      --metadata canonical="$(SITE_URL)/tags/$$slug.html" \
	      -o $(TAGS_OUT_DIR)/$$slug.html "$$f"; \
	  done; \
	  $(PANDOC_GENERATED) \
	    --metadata canonical="$(SITE_URL)/tags.html" \
	    -o $(TAGS_INDEX_HTML) $(BLOG_TAGS_MD); \
	  echo "Tags: wrote $(TAGS_INDEX_HTML) and $(TAGS_OUT_DIR)/"; \
	fi

# Runs last, once every page exists, so it can enumerate the built HTML.
sitemap: $(HTML_OUT) $(NOTFOUND_OUT) $(SITEMAP_SCRIPT) blog tags | $(OUT_DIR)
	@uv run $(SITEMAP_SCRIPT) --out-dir $(OUT_DIR) --site-url $(SITE_URL) --manifest $(BLOG_MANIFEST)

# Check the built site for broken local links and #fragments, duplicate ids,
# images without alt or reserved dimensions, skipped heading levels, leftover
# "??" cross-references and "(key?)" citations, and an unparseable feed or
# sitemap. Offline: external links are not fetched. Not part of `all`, so a
# problem it finds never blocks a build; run it before committing.
check: all
	@uv run --quiet $(CHECK_SCRIPT) --out-dir $(OUT_DIR)

$(ROBOTS_OUT): $(ROBOTS_SRC) | $(OUT_DIR)
	cp $< $@

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

# Re-pull the vendored CSL from upstream.
# Run `git diff vendor/csl` afterward to review any incoming changes.
update-csl:
	curl -fsSL $(CSL_UPSTREAM_URL) -o $(CSL_DIR)/chicago-notes.csl
	@echo "CSL refreshed from upstream. Review with: git diff $(CSL_DIR)"

.PHONY: clean check serve prune-images images-prune pages-prune articles fonts-prune update-csl csl-autoupdate blog blog-prune tags sitemap fonts
clean: ; rm -rf $(OUT_DIR)
# The preview server is scripts/serve.py, not `python3 -m http.server`, because
# the latter sends only Last-Modified: browsers then apply RFC 9111 heuristic
# freshness (~10% of the response's age) and go on showing an asset that src/
# has already replaced, no matter how many times you rebuild. serve.py sends
# Cache-Control: no-store and withholds Last-Modified so that cannot happen.
# Plain `python3` rather than `uv run` (the script is stdlib-only) keeps $$! the
# server's own PID, so the trap below actually kills it and frees the port.
serve: all
	python3 $(SERVE_SCRIPT) --directory $(OUT_DIR) --port $(SERVE_PORT) --bind localhost & \
	SERVER_PID=$$!; \
	trap "kill $$SERVER_PID 2>/dev/null" EXIT INT TERM; \
	{ find $(SRC_DIR) -name '*.md'; find css -name '*.css'; find js -name '*.js'; find templates/ -name '*.html' -o -name '*.latex'; find filters/ -name '*.lua'; } | entr $(MAKE) all; \
	kill $$SERVER_PID 2>/dev/null
