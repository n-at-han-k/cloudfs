# AGENTS.md

## NIX devshell

Use `nix develop --command`.

##

OpenVFS is written in Gob — Ruby-shaped source in `src/**/*.gob`
that transpiles to Go. `rake build` transpiles `src` into `build/src` and then runs
`go build`.

The gob language reference lives in `docs/SPEC.md` and `docs/TOUR.md`. **Read them before
writing gob.** Most of this file exists because a handful of Go/Ruby habits are not gob,
and gob fails late and quietly on them.

## Before you commit: `rake build` must be green

`gob vet src` is **not** a sufficient check. It reports "no offenses detected" on source
that fails to transpile *and* on source that transpiles into Go that will not compile.
Only `rake build` tells you the truth.

```sh
rake build
```

## A gob syntax error does not name the file it is in

```
gob: transpile src/main.gob
gob: syntax error, unexpected ',', expecting 'then' or '\n' or ';'
```

The error is **not** necessarily in `src/main.gob`. gob parses a whole package at once,
so it reports the first file of the package and the error can be in any sibling — above,
`src/main.gob`, `src/service.gob`, `src/socket.gob` or `src/syncer.gob`.

Nor is there a line number. Copy each file into a directory of its own and transpile it
alone; only the file that actually contains the error will fail:

```sh
for f in $(find src -name '*.gob'); do
  d=$(mktemp -d)/$(echo "$f" | tr / _); mkdir -p "$d"; cp "$f" "$d/"
  printf '%-40s ' "$f"
  gob transpile "$d/$(basename "$f")" -o "$d/out" 2>&1 | grep 'syntax error' || echo OK
done
```

Then grep that one file for the constructs below.

`rake build` stops at the first error, and a syntax error hides every type error behind
it — so a green transpile is not progress, it just uncovers the next layer. One mistake
below is greppable; check it before you build, not one `rake build` at a time (three
more greps are at the end of **Recurring mistakes** — run those too):

```sh
grep -rnE '^[[:space:]]*(if|unless) [A-Za-z_][A-Za-z0-9_]*[eE]rr[[:space:]]*$' src --include='*.gob' \
  | grep -vE '(if|unless) err[[:space:]]*$'
```

Every hit needs `!= nil` written out. It is clean on the current tree.

## Recurring mistakes

These keep coming back. They all look like reasonable Go or Ruby, and none of them are gob.

### `if init; cond` does not exist

gob has no Go-style init statement in a condition. `docs/SPEC.md` documents exactly three
condition forms: `if err`, `if err != nil`, and `if (name = expr)`.

```ruby
if _, ok = handled[e.Path]; ok      # syntax error, unexpected ','
if _, err = os.Stat(src); err == nil # syntax error, unexpected ','
```

For comma-ok, use the parenthesized assignment — it emits the Go idiom:

```ruby
if (_, ok = handled[e.Path])        # -> if _, ok := handled[e.Path]; ok {
```

The binding is scoped to the `if`, so it shadows an outer `ok`. Give each one its own
name (`okOld`, `okNew`) rather than reusing one.

Every error variable you are forced to invent this way (`statErr`, `serr`, `perr`) loses
`if err` expansion — see two sections below.

**The parenthesized form keys off the variable's name.** A value named `err*`
becomes `err != nil`; anything else is used as the condition verbatim:

```ruby
if (_, err = os.Stat(p))            # -> if _, err := os.Stat(p); err != nil {
if (err = f())                      # -> if err := f(); err != nil {
if (uerr = f())                     # -> if uerr := f(); uerr {   <- won't compile
```

So it cannot express `err == nil`, and `unless (_, err = f())` emits `!err`, which is not
valid Go. When you want the nil case, split it:

```ruby
_, statErr = os.Stat(src)
if statErr == nil
```

A parenthesized condition with `;` inside — `if (_, perr = url.Parse(href); perr == nil)` —
is worse than a syntax error: it *parses*, and silently emits `if nil { ... }` with the
assignment dropped, so you get `undefined: u` from the Go compiler instead. Split those too.

**A name that is not `err*` fails at `go build`** with `non-boolean condition in if
statement`, which names the generated Go and not the gob source. It bites exactly where the surrounding
code forced you to invent a name — a second error in one scope, or any error inside a
lambda (see the next section). Use the plain two-line form for those:

```ruby
uerr = unix.Unmount(path, unix.MNT_DETACH)
if uerr != nil
```

Greppable, and clean on the current tree:

```sh
grep -rnE 'if \([A-Za-z][A-Za-z0-9_]* =' src --include='*.gob' | grep -v 'if (err ='
grep -rnE 'if \(_, [A-Za-z][A-Za-z0-9_]* =' src --include='*.gob' | grep -vE 'if \(_, (err|ok)'
```

The first finds a single-value condition bound to anything but `err`; the second a
comma-ok bound to anything but `err` or `ok`. Both are clean on the current tree.

### `if err` only expands for the literal name `err`

A bare identifier condition becomes `!= nil` **only** when it is spelled `err`. Every
other error variable needs the comparison written out:

```ruby
if relErr                 # -> if relErr { ... }  "non-boolean condition in if statement"
if relErr != nil          # correct
```

The same applies inside a compound condition, where even `err` is not expanded:

```ruby
if err && !os.IsNotExist(err)        # mismatched types error and bool
if err != nil && !os.IsNotExist(err) # correct
```

**`err` is never declared, only assigned.** gob emits `err = ...` for the name `err`
where it emits `x := ...` for every other name. So a fresh error in a nested scope is
either a compile error or, worse, silently the *outer* `err`:

```ruby
def Run(ctx) # (context.Context) -> error
  err = os.MkdirAll(path, 0755)      # -> err := ...

  go lambda { |event| # (directory.Event)
    if (err = self.journal.Forget(event.Path))   # -> err = ...  assigns Run's err
      ...
    end
  }.()
end
```

That compiles and is a data race: the goroutine writes the enclosing function's `err`.
With no outer `err` in scope it fails instead with `undefined: err`. Either way, give an
error inside a lambda its own name (`forgetErr`, `recErr`, `statErr`) — which is why the
tree is full of them — and then spell out `!= nil`, per the rule above.

### A variadic spread is `*args`, never `args...`

`args...` in a call argument is **silently replaced with `nil`**. It transpiles and
compiles, so the only symptom is the callee receiving one nil argument:

```ruby
fmt.Println(*args)   # -> fmt.Println(args...)   correct
fmt.Println(args...) # -> fmt.Println(nil)       wrong, and silent
```

Greppable, and clean on the current tree:

```sh
grep -rnE '[A-Za-z0-9_)\]]\.\.\.\s*\)' src --include='*.gob'
```

### `append` is a function, not a method

gob passes `.append` through verbatim, so it transpiles cleanly and then fails at
`go build` with `has no field or method append`:

```ruby
actions = actions.append(x)   # []SyncAction has no field or method append
actions = append(actions, x)  # correct
```

`docs/SPEC.md` lists `len`, `cap`, `append`, `copy`, `delete` and `clear` as Go builtins —
all of them are called, never dotted.

### Slice bounds use `...`, never `:`

```ruby
buf = buf[1:]      # syntax error, unexpected ':', expecting ']'
buf = buf[1...]    # correct
```

`x[]` -> `x[:]`, `x[...n]` -> `x[:n]`, `x[n...]` -> `x[n:]`, `x[n...m]` -> `x[n:m]`.
`x[n, m]` is worse than an error: it parses and emits a truncated statement.

### Struct tags are comments

A tag passed as a third positional argument is **silently discarded along with the whole
field**. The struct comes out as `type Response struct{}` and every use of it fails:

```ruby
attr_accessor :Href, string, `xml:"DAV: href"`   # field dropped entirely
attr_accessor :Href, string # `xml:"DAV: href"`  # correct
```

### `x[i].field` silently becomes `nil.field`

Indexing and then selecting a field is parsed but mistranslated — the receiver is
dropped and replaced with `nil`, so `go build` fails with `use of untyped nil`
somewhere that looks nothing like the gob source. It applies to slices and maps,
at any nesting, inside a lambda or not:

```ruby
return items[i].Name        # -> return nil.Name
fmt.Println(m["k"].Path)    # -> fmt.Println(nil.Path)
```

A *method* call on the same receiver is fine, so only field access is affected:

```ruby
return items[i].Before(items[j])   # correct, emits items[i].Before(items[j])
```

Bind the element to a local and select from that:

```ruby
a = items[i]
b = items[j]
return a.Name < b.Name
```

Greppable, and clean on the current tree:

```sh
grep -rnE '[A-Za-z0-9_)\]]\[[^]]+\]\.[A-Za-z_]' src --include='*.gob' \
  | grep -vE '(Array|Hash|Chan|Proc|Struct)\[' \
  | grep -vE '\]\.[A-Za-z_][A-Za-z0-9_]*\('
```

### Do not name a local after an imported package

Ordinary Go shadowing, but easy to miss across a long method:

```ruby
url = self.urlFor(dir)   # shadows net/url; url.Parse later fails
target = self.urlFor(dir)
```

### Keep `require` in sync with what you use

Go rejects unused imports and gob does not prune them, so deleting the last caller of a
package breaks the build. When you remove code, check whether `strings`, `time`, `io/fs`
or a `src/...` package went with it.

### `←` takes a bare identifier, not an expression

With a selector on the left, the right side of `←` must be a single name. Anything else
either fails to lex or, worse, is silently dropped. Parentheses do not help.

```ruby
job.pause.←.Struct[].new()    # illegal character U+2190 '←'
job.pause ← Struct[].new()    # parses, emits nothing at all
job.pause ← (Struct[].new())  # parses, emits nothing at all
signal = Struct[].new()       # correct
job.pause.←.signal
```

The spaced `ch ← value` form in `docs/SPEC.md` needs a bare name on the *left* too:
`ch ← Struct[].new()` is fine, `job.pause ← Struct[].new()` vanishes. Receives
(`when ←.ctx.Done()`) are unaffected.

### Signature comments are Go, not gob

A `# (...)` type comment is copied through verbatim, so a gob type form in one reaches the
Go compiler untranslated. Only the comment is Go; the body still uses `Hash[...]`:

```ruby
def writeJSON(c, obj) # (net.Conn, Hash[string, any]) -> error   # undefined: Hash
def writeJSON(c, obj) # (net.Conn, map[string]any) -> error      # correct
```

Both of these are greppable, and clean on the current tree:

```sh
grep -rnE '\.←\.[^ ]*[.([]' src --include='*.gob'          # expression after ←
grep -rnE '[A-Za-z0-9_]\.[A-Za-z0-9_]+ +← ' src --include='*.gob'  # selector before spaced ←
grep -rnE '#.*(Hash|Array|Chan|Proc|Struct)\[' src --include='*.gob' # gob type in a comment
grep -rnE '(Array|Hash|Chan|Proc|Struct)\[[^]]*\*' src --include='*.gob' # *T in a gob type bracket; use @@T
```

## Debugging the generated Go

When a Go compile error makes no sense against the gob source, read what gob actually
emitted — `build/src/` mirrors `src/`, and the error's file/line refer to that tree:

```sh
gob transpile src -o ./build/src   # rake build wipes build/, so re-run this
sed -n '120,170p' build/src/syncer.go
```

An empty `struct{}`, an `if nil {`, or a dropped statement in the generated Go means gob
did not understand the gob source — not that your Go is wrong.

## Verifying a construct in isolation

Rather than guessing which spelling gob accepts, transpile a scratch file and read the Go:

```sh
d=$(mktemp -d); cat > "$d/t.gob" <<'GOB'
require "fmt"

module Main
  def main # ()
    m = make(Hash[string, bool])
    if (_, ok = m["a"])
      fmt.Println(ok)
    end
  end
end
GOB
gob transpile "$d/t.gob" -o "$d/out" && cat "$d/out"
```

`docs/SPEC.md` points at gob's own `test/cases/` golden pairs as the authoritative list of
supported syntax.
