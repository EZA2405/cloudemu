package snapshot

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"slices"
)

// ErrJSON means a JSONReader read something that is not JSON.
var ErrJSON = errors.New("invalid JSON")

// readBuffer keeps the reads of a file or connection few.
const readBuffer = 64 << 10

// JSONReader reads one JSON document as a stream. json.Decoder does that too,
// but it goes through every byte several times, which is most of the time a
// large snapshot takes to load. A document that stops too early gives
// io.ErrUnexpectedEOF.
type JSONReader struct {
	r   *bufio.Reader
	raw []byte // the last value of Raw
}

// NewJSONReader returns a JSONReader of the document in r.
func NewJSONReader(r io.Reader) *JSONReader {
	return &JSONReader{r: bufio.NewReaderSize(r, readBuffer)}
}

// Object calls member with the name of each member of the next value, which
// must be an object. member reads the value.
func (j *JSONReader) Object(member func(name string) error) error {
	return j.list('{', '}', func() error {
		var name string
		if err := j.Value(&name); err != nil {
			return err
		}

		if err := j.want(':'); err != nil {
			return err
		}

		return member(name)
	})
}

// Array calls element for each element of the next value, which must be an
// array. element reads the value.
func (j *JSONReader) Array(element func() error) error { return j.list('[', ']', element) }

func (j *JSONReader) list(open, end byte, item func() error) error {
	if err := j.want(open); err != nil {
		return err
	}

	if c, err := j.peek(); err != nil {
		return err
	} else if c == end {
		return j.want(end)
	}

	for {
		if err := item(); err != nil {
			return err
		}

		c, err := j.peek()
		if err != nil {
			return err
		}

		if c == end {
			return j.want(end)
		}

		if err := j.want(','); err != nil {
			return err
		}
	}
}

// Value decodes the next value into v.
func (j *JSONReader) Value(v any) error {
	raw, err := j.Raw()
	if err != nil {
		return err
	}

	return json.Unmarshal(raw, v)
}

// Raw returns the next value without the white space between its tokens, until
// the next call of a method. It only finds the end of the value, so what it
// returns is JSON if the document is.
func (j *JSONReader) Raw() ([]byte, error) {
	if _, err := j.peek(); err != nil {
		return nil, err
	}

	j.raw = j.raw[:0]

	for s := (valueScan{}); ; {
		if _, err := j.r.Peek(1); err != nil {
			return nil, early(err)
		}

		b, _ := j.r.Peek(j.r.Buffered()) // never more than there is
		n, done := j.take(&s, b)
		_, _ = j.r.Discard(n) // read already

		if done {
			return j.raw, nil
		}
	}
}

// End fails unless nothing but white space is left.
func (j *JSONReader) End() error {
	c, err := j.peek()

	switch {
	case errors.Is(err, io.ErrUnexpectedEOF):
		return nil
	case err != nil:
		return err
	default:
		return fmt.Errorf("%w: %q after the end", ErrJSON, c)
	}
}

// take adds the part of the value that is in b to raw and returns its length.
func (j *JSONReader) take(s *valueScan, b []byte) (n int, done bool) {
	for n < len(b) && !done {
		start := n
		n, done = s.next(b, n)

		if free := cap(j.raw) - len(j.raw); free < n-start {
			// Twice the size each time, so a large value is not copied often.
			j.raw = slices.Grow(j.raw, max(len(j.raw), n-start))
		}

		j.raw = append(j.raw, b[start:n]...)

		for !done && !s.quoted && n < len(b) && isSpace(b[n]) {
			n++
			// White space ends a number or a word.
			done = s.depth == 0
		}
	}

	return n, done
}

// valueScan is where in a value the last scan stopped.
type valueScan struct {
	depth   int  // of open objects and arrays
	quoted  bool // in a string
	escaped bool // after a backslash
}

// next returns the end of the part of the value that starts at b[i] and has no
// white space to drop, and whether the value ends there.
func (s *valueScan) next(b []byte, i int) (end int, done bool) {
	for ; i < len(b); i++ {
		if s.quoted {
			if i = s.text(b, i); i == len(b) {
				break
			}

			if s.quoted = false; s.depth == 0 {
				return i + 1, true
			}

			continue
		}

		switch b[i] {
		case ' ', '\t', '\r', '\n':
			return i, false
		case '"':
			s.quoted = true
		case '{', '[':
			s.depth++
		case '}', ']', ',', ':':
			if s.depth == 0 { // of the list the value is in
				return i, true
			}

			if s.close(b[i]) {
				return i + 1, true
			}
		}
	}

	return i, false
}

// close goes on after a token that ends or separates values, and reports
// whether it ends the value.
func (s *valueScan) close(token byte) bool {
	if token == '}' || token == ']' {
		s.depth--
	}

	return s.depth == 0
}

// text returns the place of the quote that ends the string b[i] is in, or
// len(b).
func (s *valueScan) text(b []byte, i int) int {
	for ; i < len(b); i++ {
		switch {
		case s.escaped:
			s.escaped = false
		case b[i] == '\\':
			s.escaped = true
		case b[i] == '"':
			return i
		}
	}

	return i
}

// want reads the token c.
func (j *JSONReader) want(c byte) error {
	got, err := j.peek()
	if err != nil {
		return err
	}

	if got != c {
		return fmt.Errorf("%w: %q where %q should be", ErrJSON, got, c)
	}

	_, err = j.r.Discard(1)

	return err
}

// peek returns the first byte of the next token.
func (j *JSONReader) peek() (byte, error) {
	for {
		b, err := j.r.Peek(1)
		if err != nil {
			return 0, early(err)
		}

		if !isSpace(b[0]) {
			return b[0], nil
		}

		_, _ = j.r.Discard(1) // read already
	}
}

func isSpace(c byte) bool { return c == ' ' || c == '\t' || c == '\r' || c == '\n' }

// early is err of a read where the document should go on.
func early(err error) error {
	if errors.Is(err, io.EOF) {
		return io.ErrUnexpectedEOF
	}

	return err
}
