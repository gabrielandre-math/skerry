import "."

// The assistant under the pointer.
Aide { id: peek; implicitWidth: 350; most: 5; onWanted: Store.talk(peek) }
