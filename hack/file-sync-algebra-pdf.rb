#!/usr/bin/env ruby
# frozen_string_literal: true

# Builds a PDF describing OpenVFS's file synchronization in the command algebra
# of Ramsey and Csirmaz, "An Algebraic Approach to File Synchronization"
# (FSE 2001) -- docs/algebra.pdf.
#
#   ruby hack/file-sync-algebra-pdf.rb [--open]
#
# The document lives in the __END__ section below as Markdown. Each $$...$$ is
# rendered to a PNG by hack/math2img (built on demand) and swapped for an image
# reference; pandoc then turns the Markdown into the PDF.

require "fileutils"
require "open3"

ROOT = File.expand_path("..", __dir__)
MATH2IMG_SRC = File.join(ROOT, "hack/math2img")
MATH2IMG_BIN = File.join(MATH2IMG_SRC, "math2img")
WORK_DIR = File.join(ROOT, "tmp/file-sync-algebra")
OUT_PDF = File.join(ROOT, "tmp/file-sync-algebra.pdf")

# Rendered at FONT_PT * SCALE pixels so the images stay crisp when pandoc
# places them; the width attribute below scales them back down.
FONT_PT = 11
SCALE = 4

# The document carries display math only, so math2img's output order is a
# straight left-to-right scan: the nth $$...$$ is equation_000n.png. Keeping
# inline $...$ out of the prose is what makes that mapping safe.
DISPLAY_MATH = /\$\$(.+?)\$\$/m

def sh!(*cmd, chdir: nil)
  out, status = Open3.capture2e(*cmd, **(chdir ? { chdir: chdir } : {}))
  abort "#{cmd.join(" ")} failed:\n#{out}" unless status.success?
  out
end

def build_math2img
  sources = Dir[File.join(MATH2IMG_SRC, "*.go")]
  return if File.executable?(MATH2IMG_BIN) &&
            File.mtime(MATH2IMG_BIN) > sources.map { |f| File.mtime(f) }.max

  warn "building math2img"
  sh!("go", "build", "-o", "math2img", ".", chdir: MATH2IMG_SRC)
end

# Width and height in pixels, straight out of the PNG IHDR chunk.
def png_width(path)
  File.binread(path, 24)[16, 8].unpack1("N")
end

def build
  build_math2img

  FileUtils.rm_rf(WORK_DIR)
  FileUtils.mkdir_p(WORK_DIR)

  markdown = DATA.read
  source = File.join(WORK_DIR, "document.md")
  File.write(source, markdown)

  warn sh!(MATH2IMG_BIN, "-i", source, "-o", WORK_DIR,
           "--theme", "light", "--font-size", FONT_PT.to_s, "--scale", SCALE.to_s)

  # Swap each equation for the image math2img produced for it.
  n = 0
  rendered = markdown.gsub(DISPLAY_MATH) do
    n += 1
    png = File.join(WORK_DIR, format("equation_%04d.png", n))
    abort "math2img did not produce #{png}" unless File.exist?(png)
    "![](#{File.basename(png)}){width=#{(png_width(png).to_f / SCALE).round}pt}"
  end

  final = File.join(WORK_DIR, "rendered.md")
  File.write(final, rendered)

  FileUtils.mkdir_p(File.dirname(OUT_PDF))
  # typst resolves image paths against its own root, so run pandoc from the
  # directory holding both the markdown and the PNGs.
  sh!("pandoc", File.basename(final), "-o", OUT_PDF,
      "--pdf-engine", "typst",
      "-V", "margin-x=2cm", "-V", "margin-y=2cm",
      "-V", "fontsize=#{FONT_PT}pt",
      # typst's own bundled faces, so nothing has to be installed.
      "-V", "mainfont=Libertinus Serif",
      "-V", "monofont=DejaVu Sans Mono",
      chdir: WORK_DIR)

  puts "wrote #{OUT_PDF} (#{n} equations)"
end

def open_pdf
  opener = ENV.fetch("PATH", "").split(File::PATH_SEPARATOR)
              .product(["xdg-open", "open"])
              .map { |dir, exe| File.join(dir, exe) }
              .find { |f| File.executable?(f) }
  return warn("no xdg-open on PATH; #{OUT_PDF} is built") unless opener

  Process.detach(Process.spawn(opener, OUT_PDF, out: File::NULL, err: File::NULL))
end

build
open_pdf if ARGV.include?("--open")

__END__
% OpenVFS file synchronization in the command algebra

The sync process of `src/syncer.gob`, written in the algebra of Ramsey and
Csirmaz, *An Algebraic Approach to File Synchronization* (FSE 2001). Law
numbers are theirs, Table 1.

## 1. State

Three stores. L is the mount, R is the WebDAV server, and O is the
archive: the `last_synced_*` columns of the journal row, which is the paper's
snapshot of the previous synchronization.

$$
\begin{array}{ll}
L(\pi) \in \{ \mathrm{File}_D(m, x),\; \mathrm{File}_P(m, \rho),\; \mathrm{Dir}(m),\; \bot \}
  & \rho = \langle e, \varphi, s \rangle \\
R(\pi) \in \{ \mathrm{File}(m, \rho),\; \mathrm{Dir}(m),\; \bot \} & \\
O(\pi) \in \{ \mathrm{File}(m, \rho),\; \mathrm{Dir}(m),\; \bot \} &
\end{array}
$$

A placeholder is not a divergence. Hydration is erased by an abstraction function, and every
equation below is a statement about its result, never about L directly.

$$
\alpha(\mathrm{File}_P(m, \rho)) = \alpha(\mathrm{File}_D(m, x)) = \mathrm{File}(m, x)
$$

## 2. Update detection

Each store is compared against the archive, yielding one command per path.

$$
\Delta(O, V)(\pi) = \begin{cases}
\mathrm{create}(\pi, V(\pi)) & \text{if } O(\pi) = \bot \wedge V(\pi) \neq \bot \\
\mathrm{remove}(\pi) & \text{if } O(\pi) \neq \bot \wedge V(\pi) = \bot \\
\mathrm{edit}(\pi, V(\pi)) & \text{if } O(\pi) \neq \bot \wedge V(\pi) \neq \bot \wedge V(\pi) \not\approx O(\pi) \\
\mathrm{skip} & \text{otherwise}
\end{cases}
$$

$$
S_L = \Delta(O, L) \qquad S_R = \Delta(O, R)
$$

Each sequence is taken in canonical order: edit on directories, create in
preorder, remove in postorder, edit on files.

## 3. Change tests, as OpenVFS instantiates them

The ETag is the paper's content fingerprint, and g is the scan generation
counter.

$$
\begin{array}{lll}
L(\pi) \not\approx O(\pi) & \Leftrightarrow &
  \mathrm{mtime} \neq \mathrm{mtime}_0 \vee \mathrm{size} \neq \mathrm{size}_0 \vee \mathrm{dirty} \\
L(\pi) \approx O(\pi) & \Leftarrow & \sigma(\pi) = P \\
R(\pi) \not\approx O(\pi) & \Leftrightarrow & e \neq e_0 \vee \varphi \neq \varphi_0 \vee s \neq s_0 \\
R(\pi) = \bot & \Leftrightarrow & \mathrm{seen}(\pi) \neq g
\end{array}
$$

## 4. Reconciliation

For each path, the pair of detected commands determines what is applied where.

$$
\begin{array}{l|llll}
(S_L, S_R) & \mathrm{skip} & \mathrm{create}(\pi,Y) & \mathrm{remove}(\pi) & \mathrm{edit}(\pi,Y) \\
\hline
\mathrm{skip} & \cdot & L := \mathrm{create}(\pi,Y) & L := \mathrm{remove}(\pi) & L := \mathrm{edit}(\pi,Y) \\
\mathrm{create}(\pi,X) & R := \mathrm{create}(\pi,X) & \otimes 20 & - & - \\
\mathrm{remove}(\pi) & R := \mathrm{remove}(\pi) & - & \mathrm{forget}\ \pi & \otimes 24 \\
\mathrm{edit}(\pi,X) & R := \mathrm{edit}(\pi,X) & - & \otimes 31 & \otimes 30
\end{array}
$$

A circled times marks a conflict, numbered with the law that makes the pair
non-commuting or equal to `break`. A dash marks a pair that cannot arise: `create` requires
an empty archive entry, while `remove` and `edit` require a populated one.

## 5. Conflict resolution

The local version is set aside and the server's returns to that path. Forgetting
the row leaves the next pass with a skip against a create, so a
conflict resolves by iteration rather than within a single pass.

$$
\begin{array}{l}
S^*_L(\pi) = \mathrm{move}(\pi, \pi') \,;\, \mathrm{create}(\pi, R(\pi)) \\
\mathrm{move}(\pi, \pi') \equiv \mathrm{remove}(\pi) \,;\, \mathrm{create}(\pi', L(\pi))
  \quad (\text{law } 14,\ \pi \parallel \pi')
\end{array}
$$

## 6. One pass, and the fixpoint

$$
\begin{array}{l}
\mathrm{sync}(L, R, O) = ( S^*_L(L),\; S^*_R(R),\; O' ) \\
\alpha(L) = R \quad \text{on iterating sync until } S^*_L = S^*_R = \mathrm{skip}
\end{array}
$$

A move is recovered before reconciliation, by inode at L and by FileID at
R, and propagated as `move` rather than as `remove` ; `create`. The paper
introduces `move` only after reconciliation; doing it first costs the conflict
test on both endpoints.

------------------------------------------------------------------------

In `src/syncer.gob`: row 1 of the matrix is `OpMkdirLocal`,
`OpDownloadPlaceholder`, `OpDownloadContent` and `OpDeleteLocal`; column 1 is
`OpMkdirRemote`, `OpUpload` and `OpDeleteRemote`; a circled times is `OpConflict`;
`move` is `OpMoveLocal` and `OpMoveRemote`.
