//go:build ios

package lanyard

import (
	"runtime/debug"
)

// iOS gives apps a tight memory budget before jetsam kills them. A soft limit
// makes the Go garbage collector work harder well before that point.
func init() {
	debug.SetMemoryLimit(192 << 20)
}
