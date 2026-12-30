// Plugin host in C: dlopen, no plugin-side registration. Contract and modes: ../SPEC.md
#include <dirent.h>
#include <dlfcn.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

typedef double (*evaluate_fn)(const double *, int64_t);
typedef struct { char name[256]; struct stat st; void *lib; evaluate_fn fn; int seen; } plugin;
#define EXT ".dylib"
#define COUNT 8
static double closes[COUNT] = {100, 102, 101, 105, 107, 106, 110, 109};

static evaluate_fn load(const char *path, void **lib) {
  *lib = dlopen(path, RTLD_NOW | RTLD_LOCAL);
  evaluate_fn fn = *lib ? (evaluate_fn)dlsym(*lib, "evaluate") : NULL;
  if (*lib && !fn) { dlclose(*lib); *lib = NULL; }
  return fn;
}
static int by_name(const struct dirent **a, const struct dirent **b) { return strcmp((*a)->d_name, (*b)->d_name); }
static int is_plugin(const struct dirent *e) { size_t n = strlen(e->d_name), x = strlen(EXT); return e->d_name[0] != '.' && n > x && !strcmp(e->d_name + n - x, EXT); }

static void watch(const char *dir) {
  static plugin all[512]; int used = 0; char last[8192] = "?";
  for (int first = 1;; first = 0) {
    struct dirent **files; int n = scandir(dir, &files, is_plugin, by_name);
    for (int i = 0; i < used; i++) all[i].seen = 0;
    for (int i = 0; i < n; i++) {
      char path[2048], name[256]; struct stat st;
      snprintf(path, sizeof path, "%s/%s", dir, files[i]->d_name);
      snprintf(name, sizeof name, "%.*s", (int)(strlen(files[i]->d_name) - strlen(EXT)), files[i]->d_name);
      free(files[i]);
      if (stat(path, &st)) continue;
      int k = 0; while (k < used && strcmp(all[k].name, name)) k++;
      if (k == used) { if (used == 512) continue; used++; memset(&all[k], 0, sizeof all[k]); strcpy(all[k].name, name); }
      plugin *p = &all[k]; p->seen = 1;
      if (p->st.st_ino == st.st_ino && p->st.st_size == st.st_size && !memcmp(&p->st.st_mtimespec, &st.st_mtimespec, sizeof st.st_mtimespec)) continue;
      if (p->lib) dlclose(p->lib);
      p->st = st; p->fn = load(path, &p->lib);
      if (p->fn) printf("load %s\n", name); else printf("loadfail %s %s\n", name, dlerror());
      fflush(stdout);
    }
    if (n >= 0) free(files);
    for (int i = used - 1; i >= 0; i--) if (!all[i].seen) {
      if (all[i].lib) dlclose(all[i].lib);
      printf("unload %s\n", all[i].name); all[i] = all[--used];
    }
    char line[8192] = "tick"; int done[512] = {0};
    for (int i = 0; i < used; i++) { // smallest name not printed yet
      int k = -1; for (int j = 0; j < used; j++) if (!done[j] && (k < 0 || strcmp(all[j].name, all[k].name) < 0)) k = j;
      done[k] = 1;
      if (all[k].fn) snprintf(line + strlen(line), sizeof line - strlen(line), " %s=%.10g", all[k].name, all[k].fn(closes, COUNT));
    }
    if (strcmp(line, last)) { puts(line); strcpy(last, line); }
    if (first) puts("ready");
    fflush(stdout); usleep(50000);
  }
}

static void mark(const char *label) { char b[64]; printf("mark %s\n", label); fflush(stdout); if (!fgets(b, sizeof b, stdin)) exit(1); }
static char fleet[128][2048];
static int list_fleet(const char *dir) {
  struct dirent **files; int n = scandir(dir, &files, is_plugin, by_name);
  for (int i = 0; i < n && i < 128; i++) snprintf(fleet[i], sizeof fleet[i], "%s/%s", dir, files[i]->d_name);
  return n;
}
static double once(const char *path) {
  void *lib; evaluate_fn fn = load(path, &lib);
  if (!fn) { printf("loadfail %s %s\n", path, dlerror()); exit(1); }
  double v = fn(closes, COUNT); dlclose(lib); return v;
}
static double now(void) { struct timespec t; clock_gettime(CLOCK_UPTIME_RAW, &t); return t.tv_sec * 1e9 + t.tv_nsec; }
static int cmp(const void *a, const void *b) { double x = *(const double *)a, y = *(const double *)b; return (x > y) - (x < y); }

__attribute__((noinline)) static double first_static(const double *c, int64_t n) { (void)n; __asm__(""); return c[0]; }
static double sink;
static double per_call(evaluate_fn fn) {
  double best = 1e18;
  for (int rep = 0; rep < 5; rep++) {
    int64_t n = 0; double t0 = now(), t;
    do { for (int i = 0; i < 1000000; i++) { closes[0] = i; sink += fn(closes, COUNT); } n += 1000000; t = now() - t0; } while (t < 1e8);
    if (t / n < best) best = t / n;
  }
  return best;
}
static double static_per_call(void) { // same loop, direct call
  double best = 1e18;
  for (int rep = 0; rep < 5; rep++) {
    int64_t n = 0; double t0 = now(), t;
    do { for (int i = 0; i < 1000000; i++) { closes[0] = i; sink += first_static(closes, COUNT); } n += 1000000; t = now() - t0; } while (t < 1e8);
    if (t / n < best) best = t / n;
  }
  return best;
}

typedef struct { pid_t pid; FILE *in, *out; } child;
static child start(const char *exe) {
  int a[2], b[2]; child c; if (pipe(a) || pipe(b)) exit(1);
  if (!(c.pid = fork())) { dup2(a[0], 0); dup2(b[1], 1); close(a[1]); close(b[0]); execl(exe, exe, (char *)NULL); _exit(127); }
  close(a[0]); close(b[1]); c.in = fdopen(a[1], "w"); c.out = fdopen(b[0], "r"); return c;
}
static int ask(child c, double *v) {
  char line[256];
  for (int i = 0; i < COUNT; i++) fprintf(c.in, "%.17g ", closes[i]);
  if (fputc('\n', c.in) == EOF || fflush(c.in) || !fgets(line, sizeof line, c.out)) return 0;
  *v = strtod(line, NULL); return 1;
}

int main(int argc, char **argv) {
  if (argc < 3) return 2;
  double sum = 0, v = 0;
  if (!strcmp(argv[1], "watch")) watch(argv[2]);
  if (!strcmp(argv[1], "cycles")) {
    int n = list_fleet(argv[2]);
    for (int i = 0; i < 10; i++) sum += once(fleet[0]);
    mark("warm"); for (int i = 0; i < n; i++) sum += once(fleet[i]);
    mark("c100"); for (int r = 0; r < 9; r++) for (int i = 0; i < n; i++) sum += once(fleet[i]);
    mark("c1000"); printf("sum %.6f\n", sum);
  }
  if (!strcmp(argv[1], "many")) {
    int n = list_fleet(argv[2]); void *lib; mark("empty");
    for (int i = 0; i < n; i++) { evaluate_fn fn = load(fleet[i], &lib); if (!fn) return 1; sum += fn(closes, COUNT); }
    mark("loaded"); printf("sum %.6f\n", sum);
  }
  if (!strcmp(argv[1], "bench") && argc > 3) {
    int n = list_fleet(argv[2]); static double t[128]; void *lib;
    for (int i = 0; i < n; i++) { double t0 = now(); evaluate_fn fn = load(fleet[i], &lib); sum += fn(closes, COUNT); t[i] = now() - t0; dlclose(lib); }
    qsort(t, n, sizeof *t, cmp); printf("load_us %.3f\n", t[n / 2] / 1000);
    evaluate_fn fn = load(argv[3], &lib); if (!fn) return 1;
    printf("static_ns %.3f\n", static_per_call()); printf("call_ns %.3f\n", per_call(fn));
  }
  if (!strcmp(argv[1], "proc") && argc > 3) {
    signal(SIGPIPE, SIG_IGN);
    child good = start(argv[2]); if (!ask(good, &v)) return 1;
    printf("value %.10g\n", v); static double t[2000];
    for (int i = 0; i < 2000; i++) { double t0 = now(); ask(good, &v); t[i] = now() - t0; }
    qsort(t, 2000, sizeof *t, cmp); printf("proc_us %.3f\n", t[1000] / 1000); fflush(stdout);
    child bad = start(argv[3]); int st = 0; double x;
    if (!ask(bad, &x)) { waitpid(bad.pid, &st, 0); printf("survived child ended by signal %d\n", WTERMSIG(st)); }
    if (ask(good, &v)) printf("value %.10g\n", v);
    fclose(good.in);
  }
  return 0;
}
