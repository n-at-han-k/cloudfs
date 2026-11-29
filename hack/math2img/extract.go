package main

import (
	"regexp"
	"sort"
	"strings"
)

// Equation is one math span found in a document, with its byte offsets in the
// source so that later phases can avoid re-matching text already claimed.
type Equation struct {
	Content   string
	IsDisplay bool
	Start     int
	End       int
}

type span struct{ start, end int }

func overlaps(used []span, start, end int) bool {
	for _, u := range used {
		if start < u.end && end > u.start {
			return true
		}
	}
	return false
}

const mathEnvs = `equation\*?|align\*?|gather\*?|multline\*?|displaymath|flalign\*?|eqnarray\*?|` +
	`pmatrix|bmatrix|vmatrix|Bmatrix|Vmatrix|cases`

var (
	envRe     = regexp.MustCompile(`(?s)\\begin\{(` + mathEnvs + `)\}(.*?)\\end\{(` + mathEnvs + `)\}`)
	dollarRe  = regexp.MustCompile(`(?s)\$\$(.*?)\$\$`)
	bracketRe = regexp.MustCompile(`(?s)\\\[(.*?)\\\]`)
	parenRe   = regexp.MustCompile(`(?s)\\\((.*?)\\\)`)
	inlineRe  = regexp.MustCompile("`[^`\n]+`")
)

// extractFromLatex pulls every math span out of a LaTeX/TeX document. Display
// forms are claimed first so that a $$...$$ is never also read as two $...$.
func extractFromLatex(content string) []Equation {
	var equations []Equation
	var used []span

	// Phase 1: display math environments.
	for _, loc := range envRe.FindAllStringSubmatchIndex(content, -1) {
		start, end := loc[0], loc[1]
		open := content[loc[2]:loc[3]]
		close := content[loc[6]:loc[7]]
		if open != close || overlaps(used, start, end) {
			continue
		}
		used = append(used, span{start, end})
		equations = append(equations, Equation{
			Content: content[start:end], IsDisplay: true, Start: start, End: end,
		})
	}

	// $$...$$ and \[...\], both display.
	for _, re := range []*regexp.Regexp{dollarRe, bracketRe} {
		for _, loc := range re.FindAllStringSubmatchIndex(content, -1) {
			start, end := loc[0], loc[1]
			if overlaps(used, start, end) {
				continue
			}
			used = append(used, span{start, end})
			equations = append(equations, Equation{
				Content:   strings.TrimSpace(content[loc[2]:loc[3]]),
				IsDisplay: true, Start: start, End: end,
			})
		}
	}

	// Phase 2: inline math. \(...\) first, then bare $...$.
	for _, loc := range parenRe.FindAllStringSubmatchIndex(content, -1) {
		start, end := loc[0], loc[1]
		if overlaps(used, start, end) {
			continue
		}
		used = append(used, span{start, end})
		equations = append(equations, Equation{
			Content:   strings.TrimSpace(content[loc[2]:loc[3]]),
			IsDisplay: false, Start: start, End: end,
		})
	}

	// $...$ needs a byte-level scan: a regex cannot tell an opening delimiter
	// from an escaped \$ or the second half of a $$.
	b := []byte(content)
	for i := 0; i < len(b); {
		if b[i] != '$' {
			i++
			continue
		}
		if i+1 < len(b) && b[i+1] == '$' {
			i += 2
			continue
		}
		if i > 0 && (b[i-1] == '$' || b[i-1] == '\\') {
			i++
			continue
		}

		open := i
		i++
		for i < len(b) {
			if b[i] == '$' && (i == 0 || b[i-1] != '\\') {
				if i+1 < len(b) && b[i+1] == '$' {
					i += 2
					continue
				}
				closeAt := i + 1
				if !overlaps(used, open, closeAt) {
					inner := strings.TrimSpace(content[open+1 : i])
					if inner != "" {
						used = append(used, span{open, closeAt})
						equations = append(equations, Equation{
							Content: inner, IsDisplay: false, Start: open, End: closeAt,
						})
					}
				}
				i++
				break
			}
			i++
		}
	}

	sort.SliceStable(equations, func(a, c int) bool {
		return equations[a].Start < equations[c].Start
	})
	return equations
}

// extractFromMarkdown is extractFromLatex with anything inside a fenced block
// or inline code dropped.
func extractFromMarkdown(content string) []Equation {
	code := findCodeRanges(content)
	all := extractFromLatex(content)

	kept := all[:0]
	for _, eq := range all {
		inCode := false
		for _, c := range code {
			if eq.Start >= c.start && eq.End <= c.end {
				inCode = true
				break
			}
		}
		if !inCode {
			kept = append(kept, eq)
		}
	}
	return kept
}

// findCodeRanges returns the byte ranges of Markdown code, fenced then inline.
func findCodeRanges(content string) []span {
	var ranges []span

	inFence := false
	fenceStart := 0
	pos := 0
	for _, line := range strings.Split(content, "\n") {
		offset := pos
		pos += len(line) + 1 // +1 for the newline split removed

		trimmed := strings.TrimSpace(line)
		fence := strings.HasPrefix(trimmed, "```") || strings.HasPrefix(trimmed, "~~~")
		switch {
		case !inFence && fence:
			inFence = true
			fenceStart = offset
		case inFence && fence:
			inFence = false
			ranges = append(ranges, span{fenceStart, offset + len(line)})
		}
	}

	for _, loc := range inlineRe.FindAllStringIndex(content, -1) {
		if !overlaps(ranges, loc[0], loc[1]) {
			ranges = append(ranges, span{loc[0], loc[1]})
		}
	}

	return ranges
}
