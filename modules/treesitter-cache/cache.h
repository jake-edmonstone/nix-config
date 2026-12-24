#include <dlfcn.h>
// Tree-sitter 0.27.1: replay replaces ts_query__analyze_patterns, not parsing.
// Review its writes on upgrades: three QueryStep bits, QueryPattern.is_non_local,
// and the sorted repeat_symbols_with_rootless_patterns array. Only queries
// already accepted by that analysis for this exact grammar can skip validation.
typedef struct {
  const char *path, *symbol;
  unsigned len, steps, patterns, repeats;
  const char *text, *flags, *nonlocal;
  const TSSymbol *symbols;
} CachedAnalysis;
static const CachedAnalysis analyses[] = {
#include "data.h"
};

// Let the packaged editor check hits without relying on timing or logging.
static _Thread_local unsigned hits;
__attribute__((visibility("default"))) unsigned nvim_ts_cache_hits(void) {
  return hits;
}

static bool replay(TSQuery *q, const char *src, uint32_t n) {
  for (unsigned i = 0; i < sizeof(analyses) / sizeof(analyses[0]); i++) {
    const CachedAnalysis *r = analyses + i;
    if (n != r->len || q->steps.size != r->steps ||
        q->patterns.size != r->patterns || memcmp(src, r->text, n))
      continue;
    void *h = dlopen(r->path, RTLD_NOLOAD | RTLD_NOW);
    if (!h)
      continue;
    const TSLanguage *(*language)(void) = dlsym(h, r->symbol);
    bool ok = language && language() == q->language;
    dlclose(h);
    if (!ok)
      continue;
    for (unsigned j = 0; j < r->steps; j++) {
      QueryStep *s = q->steps.contents + j;
      unsigned flags = r->flags[j] - '0';
      s->contains_captures = (flags & 1) != 0;
      s->root_pattern_guaranteed = (flags & 2) != 0;
      s->parent_pattern_guaranteed = (flags & 4) != 0;
    }
    for (unsigned j = 0; j < r->patterns; j++)
      q->patterns.contents[j].is_non_local = r->nonlocal[j] == '1';
    for (unsigned j = 0; j < r->repeats; j++)
      array_push(&q->repeat_symbols_with_rootless_patterns, r->symbols[j]);
    hits++;
    return true;
  }
#ifdef REQUIRE_HIT
  fprintf(stderr, "Unexpected query cache miss\n");
  abort();
#else
  return false;
#endif
}
