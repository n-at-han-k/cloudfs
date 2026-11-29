package main

import (
	"regexp"
	"strings"
	"unicode"
)

// ---------------------------------------------------------------------- AST --

// Node is one element of a parsed math expression. Rune fields use 0 to mean
// "absent", which is how the optional matrix and \left...\right delimiters are
// carried.
type Node interface{ node() }

type Symbol struct{ Ch rune }
type Row struct{ Children []Node }
type Frac struct{ Num, Den Node }
type Sup struct{ Base, Exp Node }
type Sub struct{ Base, Idx Node }
type SubSup struct{ Base, Lower, Upper Node }
type Sqrt struct{ Content Node }
type Text struct{ S string }
type Space struct{ Em float64 }
type Overline struct{ Content Node }
type Accent struct {
	Ch      rune
	Content Node
}
type Matrix struct {
	Rows        [][]Node
	Left, Right rune
}
type Delimited struct {
	Left, Right rune
	Content     Node
}
type Cases struct{ Rows [][]Node }

func (Symbol) node()    {}
func (Row) node()       {}
func (Frac) node()      {}
func (Sup) node()       {}
func (Sub) node()       {}
func (SubSup) node()    {}
func (Sqrt) node()      {}
func (Text) node()      {}
func (Space) node()     {}
func (Overline) node()  {}
func (Accent) node()    {}
func (Matrix) node()    {}
func (Delimited) node() {}
func (Cases) node()     {}

// ------------------------------------------------------------------- parser --

type parser struct {
	chars []rune
	pos   int
}

func (p *parser) peek() (rune, bool) {
	if p.pos >= len(p.chars) {
		return 0, false
	}
	return p.chars[p.pos], true
}

func (p *parser) advance() (rune, bool) {
	ch, ok := p.peek()
	if ok {
		p.pos++
	}
	return ch, ok
}

func (p *parser) skipWS() {
	for {
		ch, ok := p.peek()
		if !ok || !unicode.IsSpace(ch) {
			return
		}
		p.advance()
	}
}

func (p *parser) eat(ch rune) bool {
	p.skipWS()
	if c, ok := p.peek(); ok && c == ch {
		p.advance()
		return true
	}
	return false
}

func (p *parser) readUntil(stop rune) string {
	var b strings.Builder
	for {
		ch, ok := p.peek()
		if !ok || ch == stop {
			return b.String()
		}
		b.WriteRune(ch)
		p.advance()
	}
}

// readCmd reads a control-word name, or a single character for control symbols
// like \, and \\.
func (p *parser) readCmd() string {
	var b strings.Builder
	for {
		ch, ok := p.peek()
		if !ok || !isASCIILetter(ch) {
			break
		}
		b.WriteRune(ch)
		p.advance()
	}
	if b.Len() == 0 {
		if ch, ok := p.advance(); ok {
			b.WriteRune(ch)
		}
	}
	return b.String()
}

func (p *parser) readEnvName() string {
	p.eat('{')
	name := p.readUntil('}')
	p.eat('}')
	return name
}

func (p *parser) readGroup() Node {
	p.skipWS()
	if p.eat('{') {
		n := p.parseExprUntil(func(c rune) bool { return c == '}' })
		p.eat('}')
		return n
	}
	if n, ok := p.parseSingleAtom(); ok {
		return n
	}
	return Row{}
}

// parseSingleAtom reads one atom, without attaching any sub/superscripts.
func (p *parser) parseSingleAtom() (Node, bool) {
	p.skipWS()
	ch, ok := p.peek()
	if !ok {
		return nil, false
	}
	switch {
	case ch == '\\':
		p.advance()
		return p.dispatchCmd(p.readCmd())
	case ch == '{':
		return p.readGroup(), true
	case ch == '}' || ch == '&' || ch == '^' || ch == '_':
		return nil, false
	default:
		p.advance()
		return Symbol{ch}, true
	}
}

// parseExprUntil reads a run of atoms, each with its scripts attached, halting
// at stop or at a structural command (\end, \right, \\).
func (p *parser) parseExprUntil(stop func(rune) bool) Node {
	var nodes []Node

	for {
		p.skipWS()
		ch, ok := p.peek()
		if !ok || stop(ch) {
			break
		}

		switch ch {
		case '\\':
			saved := p.pos
			p.advance()
			cmd := p.readCmd()
			p.pos = saved
			if cmd == "end" || cmd == "right" || cmd == `\` {
				goto done
			}
			n, ok := p.parseSingleAtom()
			if !ok {
				goto done
			}
			nodes = append(nodes, p.maybeScripts(n))
		case '^', '_':
			nodes = append(nodes, p.maybeScripts(Row{}))
		default:
			n, ok := p.parseSingleAtom()
			if !ok {
				goto done
			}
			nodes = append(nodes, p.maybeScripts(n))
		}
	}
done:

	if len(nodes) == 1 {
		return nodes[0]
	}
	return Row{nodes}
}

// maybeScripts attaches any ^ and _ that follow an atom.
func (p *parser) maybeScripts(base Node) Node {
	var sup, sub Node
	for {
		p.skipWS()
		ch, ok := p.peek()
		if !ok {
			break
		}
		if ch == '^' && sup == nil {
			p.advance()
			sup = p.readGroup()
			continue
		}
		if ch == '_' && sub == nil {
			p.advance()
			sub = p.readGroup()
			continue
		}
		break
	}

	switch {
	case sub != nil && sup != nil:
		return SubSup{base, sub, sup}
	case sup != nil:
		return Sup{base, sup}
	case sub != nil:
		return Sub{base, sub}
	default:
		return base
	}
}

// symbols maps control words that stand for a single character.
var symbols = map[string]rune{
	// Greek lowercase
	"alpha": 'α', "beta": 'β', "gamma": 'γ', "delta": 'δ',
	"epsilon": 'ε', "varepsilon": 'ε', "zeta": 'ζ', "eta": 'η',
	"theta": 'θ', "vartheta": 'θ', "iota": 'ι', "kappa": 'κ',
	"lambda": 'λ', "mu": 'μ', "nu": 'ν', "xi": 'ξ',
	"pi": 'π', "varpi": 'π', "rho": 'ρ', "varrho": 'ρ',
	"sigma": 'σ', "varsigma": 'σ', "tau": 'τ', "upsilon": 'υ',
	"phi": 'φ', "varphi": 'φ', "chi": 'χ', "psi": 'ψ', "omega": 'ω',

	// Greek uppercase
	"Gamma": 'Γ', "Delta": 'Δ', "Theta": 'Θ', "Lambda": 'Λ',
	"Xi": 'Ξ', "Pi": 'Π', "Sigma": 'Σ', "Upsilon": 'Υ',
	"Phi": 'Φ', "Psi": 'Ψ', "Omega": 'Ω',

	// Big operators
	"sum": '∑', "prod": '∏', "int": '∫', "iint": '∬',
	"iiint": '∭', "oint": '∮', "bigcup": '⋃', "bigcap": '⋂',
	"bigoplus": '⨁', "bigotimes": '⨂', "coprod": '∐',

	// Binary operators
	"times": '×', "div": '÷', "cdot": '⋅', "pm": '±',
	"mp": '∓', "circ": '∘', "ast": '∗', "star": '⋆',
	"oplus": '⊕', "otimes": '⊗',

	// Relations
	"leq": '≤', "le": '≤', "geq": '≥', "ge": '≥',
	"neq": '≠', "ne": '≠', "approx": '≈', "equiv": '≡',
	"sim": '∼', "simeq": '≃', "cong": '≅', "propto": '∝',
	"subset": '⊂', "supset": '⊃', "subseteq": '⊆', "supseteq": '⊇',
	"in": '∈', "notin": '∉', "ni": '∋',
	"cup": '∪', "cap": '∩',
	"vee": '∨', "lor": '∨', "wedge": '∧', "land": '∧',
	"perp": '⊥', "parallel": '∥', "mid": '|',
	"ll": '≪', "gg": '≫', "prec": '≺', "succ": '≻',

	// Arrows
	"to": '→', "rightarrow": '→', "leftarrow": '←', "gets": '←',
	"leftrightarrow": '↔', "Rightarrow": '⇒', "Leftarrow": '⇐',
	"Leftrightarrow": '⇔', "iff": '⇔', "uparrow": '↑', "downarrow": '↓',
	"mapsto": '↦', "hookrightarrow": '↪',
	"longrightarrow": '⟶', "Longrightarrow": '⟹',

	// Misc
	"infty": '∞', "partial": '∂', "nabla": '∇', "forall": '∀',
	"exists": '∃', "nexists": '∄', "emptyset": '∅', "varnothing": '∅',
	"neg": '¬', "lnot": '¬', "angle": '∠', "triangle": '△',
	"bot": '⊥', "top": '⊤', "vdash": '⊢', "models": '⊨',
	"setminus": '∖', "sqsubseteq": '⊑', "sqsupseteq": '⊒',
	"prime": '′', "hbar": 'ℏ', "ell": 'ℓ', "aleph": 'ℵ',
	"Re": 'ℜ', "Im": 'ℑ',

	// Dots
	"ldots": '…', "dots": '…', "cdots": '⋯', "vdots": '⋮', "ddots": '⋱',

	// Delimiters
	"langle": '⟨', "rangle": '⟩', "lceil": '⌈', "rceil": '⌉',
	"lfloor": '⌊', "rfloor": '⌋', "lbrace": '{', "rbrace": '}',
	"{": '{', "}": '}', "lvert": '|', "rvert": '|',
	"lVert": '‖', "rVert": '‖', "|": '‖',
}

// negated maps a relation to its struck-through form, for \not.
var negated = map[rune]rune{
	'=': '≠', '<': '≮', '>': '≯', '∈': '∉', '∋': '∌',
	'≈': '≉', '≡': '≢', '∼': '≁', '≃': '≄', '≅': '≇',
	'≤': '≰', '≥': '≱', '⊂': '⊄', '⊃': '⊅', '⊆': '⊈', '⊇': '⊉',
	'∃': '∄', '∥': '∦', '⊑': '⋢', '⊒': '⋣',
}

// spaces maps the spacing commands to widths in em.
var spaces = map[string]float64{
	",": 0.17, ":": 0.22, ">": 0.22, ";": 0.28, "!": -0.17,
	"quad": 1.0, "qquad": 2.0, " ": 0.25,
}

// functionNames are set upright rather than italic, as \sin and friends.
var functionNames = map[string]bool{
	"sin": true, "cos": true, "tan": true, "cot": true, "sec": true, "csc": true,
	"arcsin": true, "arccos": true, "arctan": true,
	"sinh": true, "cosh": true, "tanh": true, "coth": true,
	"log": true, "ln": true, "exp": true,
	"lim": true, "limsup": true, "liminf": true,
	"max": true, "min": true, "sup": true, "inf": true,
	"det": true, "gcd": true, "lcm": true, "dim": true, "ker": true, "deg": true,
	"arg": true, "hom": true, "Pr": true, "mod": true,
}

// accents maps an accent command to the combining or spacing mark it draws.
var accents = map[string]rune{
	"hat": '̂', "tilde": '~', "vec": '→', "dot": '˙', "ddot": '¨',
}

// styleCmds take a group and render it unchanged; this parser carries no font
// variation, so the group is simply unwrapped.
var styleCmds = map[string]bool{
	"mathbf": true, "textbf": true, "boldsymbol": true, "bm": true,
	"mathit": true, "textit": true, "mathcal": true, "mathbb": true,
	"mathfrak": true, "mathsf": true, "mathtt": true,
}

func (p *parser) dispatchCmd(cmd string) (Node, bool) {
	switch cmd {
	case "frac", "dfrac", "tfrac":
		num := p.readGroup()
		den := p.readGroup()
		return Frac{num, den}, true

	case "sqrt":
		return Sqrt{p.readGroup()}, true

	case "overline", "bar":
		return Overline{p.readGroup()}, true

	case "text", "textrm", "mathrm", "operatorname":
		p.eat('{')
		t := p.readUntil('}')
		p.eat('}')
		return Text{t}, true

	case "left":
		ld := p.readDelimChar()
		content := p.parseExprUntil(func(rune) bool { return false })
		p.advance()  // the backslash of \right
		p.readCmd()  // "right"
		rd := p.readDelimChar()
		return Delimited{ld, rd, content}, true

	case "right":
		return nil, false

	case "begin":
		return p.parseEnv(p.readEnvName())

	case "end":
		p.readEnvName()
		return nil, false

	case `\`:
		return nil, false

	case "hline":
		// A rule at the start of a row reaches the atom parser rather than
		// parseTabular's handler; this renderer draws no rules either way.
		return Space{}, true

	case "cline":
		p.eat('{')
		p.readUntil('}')
		p.eat('}')
		return Space{}, true

	case "not":
		// \not takes the next atom; use the precomposed negated glyph when
		// one exists, since a combining slash renders poorly here.
		n, ok := p.parseSingleAtom()
		if sym, isSym := n.(Symbol); ok && isSym {
			if neg, found := negated[sym.Ch]; found {
				return Symbol{neg}, true
			}
		}
		return n, ok
	}

	if ch, ok := accents[cmd]; ok {
		return Accent{ch, p.readGroup()}, true
	}
	if styleCmds[cmd] {
		return p.readGroup(), true
	}
	if ch, ok := symbols[cmd]; ok {
		return Symbol{ch}, true
	}
	if em, ok := spaces[cmd]; ok {
		return Space{em}, true
	}
	if functionNames[cmd] {
		return Text{cmd}, true
	}

	return Text{`\` + cmd}, true
}

func (p *parser) readDelimChar() rune {
	p.skipWS()
	ch, ok := p.peek()
	if !ok {
		return 0
	}
	if ch != '\\' {
		p.advance()
		if ch == '.' {
			return 0
		}
		return ch
	}

	p.advance()
	switch cmd := p.readCmd(); cmd {
	case "{", "lbrace":
		return '{'
	case "}", "rbrace":
		return '}'
	case "|", "lVert", "rVert":
		return '‖'
	case "lvert", "rvert":
		return '|'
	default:
		if c, ok := symbols[cmd]; ok {
			return c
		}
		return '.'
	}
}

func (p *parser) parseEnv(env string) (Node, bool) {
	switch env {
	case "pmatrix":
		return Matrix{p.parseTabular(), '(', ')'}, true
	case "bmatrix":
		return Matrix{p.parseTabular(), '[', ']'}, true
	case "Bmatrix":
		return Matrix{p.parseTabular(), '{', '}'}, true
	case "vmatrix":
		return Matrix{p.parseTabular(), '|', '|'}, true
	case "Vmatrix":
		return Matrix{p.parseTabular(), '‖', '‖'}, true
	case "matrix", "smallmatrix":
		return Matrix{Rows: p.parseTabular()}, true
	case "cases":
		return Cases{p.parseTabular()}, true
	case "array":
		p.skipWS()
		if ch, ok := p.peek(); ok && ch == '{' {
			p.eat('{')
			p.readUntil('}')
			p.eat('}')
		}
		return Matrix{Rows: p.parseTabular()}, true
	default:
		// aligned, gather, equation and so on: rows of cells.
		rows := p.parseTabular()
		if len(rows) == 1 && len(rows[0]) == 1 {
			return rows[0][0], true
		}
		return Matrix{Rows: rows}, true
	}
}

// parseTabular reads cells separated by & and rows separated by \\, up to the
// matching \end.
func (p *parser) parseTabular() [][]Node {
	var rows [][]Node
	var row []Node

	for {
		cell := p.parseExprUntil(func(c rune) bool { return c == '&' })

		p.skipWS()
		ch, ok := p.peek()
		if !ok {
			row = append(row, cell)
			break
		}

		if ch == '&' {
			p.advance()
			row = append(row, cell)
			continue
		}

		if ch != '\\' {
			row = append(row, cell)
			break
		}

		saved := p.pos
		p.advance()
		cmd := p.readCmd()
		switch {
		case cmd == "end":
			p.readEnvName()
			row = append(row, cell)
			rows = append(rows, row)
			return rows

		case cmd == `\`:
			row = append(row, cell)
			rows = append(rows, row)
			row = nil
			p.skipWS()
			if c, ok := p.peek(); ok && c == '[' { // optional \\[2pt]
				p.advance()
				p.readUntil(']')
				p.eat(']')
			}

		case cmd == "hline":
			// no cell contribution

		case cmd == "cline":
			p.eat('{')
			p.readUntil('}')
			p.eat('}')

		default:
			p.pos = saved
			row = append(row, cell)
			rows = append(rows, row)
			return rows
		}
	}

	if len(row) > 0 {
		rows = append(rows, row)
	}
	return rows
}

func isASCIILetter(ch rune) bool {
	return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
}

var envWrapperRe = regexp.MustCompile(
	`(?s)^\\begin\{(equation\*?|displaymath|math)\}(.*?)\\end\{(equation\*?|displaymath|math)\}$`)

// stripEnvWrapper removes a redundant outer \begin{equation}...\end{equation},
// which carries no layout of its own.
func stripEnvWrapper(input string) string {
	input = strings.TrimSpace(input)
	if mm := envWrapperRe.FindStringSubmatch(input); mm != nil && mm[1] == mm[3] {
		return strings.TrimSpace(mm[2])
	}
	return input
}

// Parse turns a LaTeX math expression into an AST.
func Parse(input string) Node {
	p := &parser{chars: []rune(stripEnvWrapper(input))}
	return p.parseExprUntil(func(rune) bool { return false })
}
