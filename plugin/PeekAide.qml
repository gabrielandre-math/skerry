import "."

// The assistant under the pointer.
Aide { id: peek; implicitWidth: 372; block: true; most: 5; onWanted: Store.talk(peek) }
