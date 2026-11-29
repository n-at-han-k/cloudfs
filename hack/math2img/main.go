// Command math2img extracts math equations from a LaTeX/TeX or Markdown
// document and renders each as a PNG.
//
// A Go port of the Rust tool at github.com/juntao/math-images-skill; the
// original sources are kept alongside in ./rust for reference.
//
//	math2img -i paper.tex -o out/ --theme light
package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

const version = "0.1.4"

type config struct {
	input    string
	output   string
	theme    Theme
	fontSize float64
	scale    float64
}

func usage() {
	fmt.Fprint(os.Stderr, `math2img - Extract math equations from LaTeX/Markdown and render as PNG

USAGE:
    math2img -i <INPUT> [OPTIONS]

OPTIONS:
    -i, --input <FILE>       Input file (LaTeX/TeX or Markdown)
    -o, --output <DIR>       Output directory for PNG images [default: .]
    --theme <dark|light>     Color theme [default: dark]
    --font-size <N>          Font size in points [default: 24]
    --scale <N>              Render scale factor [default: 3.0]
    -h, --help               Print help
    -V, --version            Print version
`)
}

func parseArgs(args []string) config {
	cfg := config{output: ".", theme: Dark, fontSize: 24, scale: 3}

	// next consumes the value following a flag, if there is one.
	next := func(i *int) (string, bool) {
		if *i+1 < len(args) {
			*i++
			return args[*i], true
		}
		return "", false
	}

	for i := 0; i < len(args); i++ {
		switch arg := args[i]; arg {
		case "-i", "--input":
			if v, ok := next(&i); ok {
				cfg.input = v
			}
		case "-o", "--output":
			if v, ok := next(&i); ok {
				cfg.output = v
			}
		case "--theme":
			if v, ok := next(&i); ok && v == "light" {
				cfg.theme = Light
			}
		case "--font-size":
			if v, ok := next(&i); ok {
				if f, err := strconv.ParseFloat(v, 64); err == nil {
					cfg.fontSize = f
				}
			}
		case "--scale":
			if v, ok := next(&i); ok {
				if f, err := strconv.ParseFloat(v, 64); err == nil {
					cfg.scale = f
				}
			}
		case "-h", "--help":
			usage()
			os.Exit(0)
		case "-V", "--version":
			fmt.Printf("math2img %s\n", version)
			os.Exit(0)
		default:
			if cfg.input == "" {
				cfg.input = arg
				continue
			}
			fmt.Fprintf(os.Stderr, "Unknown argument: %s\n", arg)
			usage()
			os.Exit(1)
		}
	}

	if cfg.input == "" {
		fmt.Fprintln(os.Stderr, "Error: input file is required")
		usage()
		os.Exit(1)
	}
	return cfg
}

func isMarkdown(path string) bool {
	switch strings.ToLower(filepath.Ext(path)) {
	case ".md", ".markdown", ".mdx":
		return true
	}
	return false
}

func truncate(s string, maxLen int) string {
	s = strings.ReplaceAll(s, "\n", " ")
	if len(s) <= maxLen {
		return s
	}
	return s[:maxLen] + "..."
}

func run() error {
	cfg := parseArgs(os.Args[1:])

	content, err := os.ReadFile(cfg.input)
	if err != nil {
		return fmt.Errorf("failed to read %q: %w", cfg.input, err)
	}

	var equations []Equation
	if isMarkdown(cfg.input) {
		equations = extractFromMarkdown(string(content))
	} else {
		equations = extractFromLatex(string(content))
	}

	if len(equations) == 0 {
		fmt.Fprintf(os.Stderr, "No math equations found in %q\n", cfg.input)
		return nil
	}
	fmt.Fprintf(os.Stderr, "Found %d equation(s) in %q\n", len(equations), cfg.input)

	if err := os.MkdirAll(cfg.output, 0o755); err != nil {
		return err
	}

	renderer, err := NewRenderer()
	if err != nil {
		return err
	}

	ok := 0
	for i, eq := range equations {
		out := filepath.Join(cfg.output, fmt.Sprintf("equation_%04d.png", i+1))

		kind := "inline "
		if eq.IsDisplay {
			kind = "display"
		}

		if err := renderer.RenderEquation(Parse(eq.Content), cfg.theme, cfg.fontSize, cfg.scale, out); err != nil {
			fmt.Fprintf(os.Stderr, "  [ERROR] equation %d: %v\n", i+1, err)
			continue
		}
		fmt.Fprintf(os.Stderr, "  [%s] %s -> %s\n", kind, truncate(eq.Content, 60), out)
		ok++
	}

	fmt.Fprintf(os.Stderr, "Done. %d/%d equations rendered to %q\n", ok, len(equations), cfg.output)
	return nil
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintf(os.Stderr, "error: %v\n", err)
		os.Exit(1)
	}
}
