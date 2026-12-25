#ifdef CHECK_API
#include <tree_sitter/api.h>
#else
#include "lib/src/lib.c"
#endif
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
  if (argc != 4) {
    fprintf(stderr, "usage: %s parser symbol query\n", argv[0]);
    return 1;
  }
  void *handle = dlopen(argv[1], RTLD_NOW);
  if (!handle) {
    fprintf(stderr, "%s: %s: %s\n", argv[3], argv[1], dlerror());
    return 1;
  }
  const TSLanguage *(*language)(void) = dlsym(handle, argv[2]);
  if (!language) {
    fprintf(stderr, "%s: %s: missing %s\n", argv[3], argv[1], argv[2]);
    return 1;
  }

  FILE *f = fopen(argv[3], "rb");
  if (!f || fseek(f, 0, SEEK_END)) {
    perror(argv[3]);
    return 1;
  }
  long n = ftell(f);
  if (n < 0 || n > UINT32_MAX) {
    fprintf(stderr, "%s: invalid query length %ld\n", argv[3], n);
    return 1;
  }
  rewind(f);
  char *text = malloc(n + 1);
  if (!text || fread(text, 1, n, f) != (size_t)n) {
    fprintf(stderr, "%s: cannot read %ld bytes\n", argv[3], n);
    return 1;
  }
  fclose(f);
  uint32_t offset;
  TSQueryError err;
  TSQuery *q = ts_query_new(language(), text, n, &offset, &err);
  if (!q) {
    fprintf(stderr, "%s: query error %d at %u\n", argv[3], err, offset);
    return 2;
  }
#ifdef CHECK_API
  // Compare observable results independently of the private encoding below.
  printf("%s ", argv[3]);
  for (uint32_t i = 0; i < ts_query_pattern_count(q); i++)
    printf("%d%d", ts_query_is_pattern_rooted(q, i),
           ts_query_is_pattern_non_local(q, i));
  putchar(' ');
  for (uint32_t i = 0; i < n; i++)
    putchar(ts_query_is_pattern_guaranteed_at_step(q, i) ? '1' : '0');
  putchar('\n');
#else
  printf("{\"%s\",\"%s\",%ld,%u,%u,%u,\"", argv[1], argv[2], n, q->steps.size,
         q->patterns.size, q->repeat_symbols_with_rootless_patterns.size);
  for (unsigned j = 0; j < n; j++)
    printf("\\%03o", (unsigned char)text[j]);
  printf("\",\"");
  for (unsigned j = 0; j < q->steps.size; j++) {
    QueryStep s = q->steps.contents[j];
    printf("%d", s.contains_captures + 2 * s.root_pattern_guaranteed +
                   4 * s.parent_pattern_guaranteed);
  }
  printf("\",\"");
  for (unsigned j = 0; j < q->patterns.size; j++)
    printf("%d", q->patterns.contents[j].is_non_local);
  printf("\",(TSSymbol[]){");
  for (unsigned j = 0; j < q->repeat_symbols_with_rootless_patterns.size; j++)
    printf("%u,", q->repeat_symbols_with_rootless_patterns.contents[j]);
  printf("0}},\n");
#endif
  ts_query_delete(q);
  free(text);
  dlclose(handle);
  if (fflush(stdout) || ferror(stdout)) {
    fprintf(stderr, "%s: cannot write results\n", argv[3]);
    return 1;
  }
  return 0;
}
