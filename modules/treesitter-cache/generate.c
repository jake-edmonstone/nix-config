#include "lib/src/lib.c"
#include <dlfcn.h>
int main(int argc, char **argv) {
  if (argc != 4)
    return 1;
  void *handle = dlopen(argv[1], RTLD_NOW);
  if (!handle) {
    fprintf(stderr, "%s", dlerror());
    return 1;
  }
  const TSLanguage *(*language)(void) = dlsym(handle, argv[2]);
  if (!language)
    return 4;

  FILE *f = fopen(argv[3], "rb");
  if (!f || fseek(f, 0, SEEK_END))
    return 1;
  long n = ftell(f);
  if (n < 0 || n > UINT32_MAX)
    return 1;
  rewind(f);
  char *text = malloc(n + 1);
  if (!text || fread(text, 1, n, f) != (size_t)n)
    return 1;
  fclose(f);
  uint32_t offset;
  TSQueryError err;
  TSQuery *q = ts_query_new(language(), text, n, &offset, &err);
  if (!q) {
    fprintf(stderr, "%s: query error %d at %u\n", argv[3], err, offset);
    return 2;
  }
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
  ts_query_delete(q);
  free(text);
  dlclose(handle);
  return fflush(stdout) != 0;
}
