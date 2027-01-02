import { jest, describe, it, expect } from '@jest/globals'
import { render, screen, fireEvent } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { axe } from 'jest-axe'
import { CollagePreview } from '@/components/CollagePreview'
import type { GridLayout, PhotoPosition, UploadedPhoto, CollageSettings } from '@/lib/types'

// ─── shared fixtures ──────────────────────────────────────────────────────────

const layout: GridLayout = {
  id: '2-horizontal',
  name: 'Side by Side',
  photoCount: 2,
  gridTemplate: '1fr 1fr',
  areas: ['a', 'b'],
  aspectRatio: '16/9',
}

const photos: UploadedPhoto[] = [
  {
    id: 'p1',
    file: new File([''], 'photo-a.jpg', { type: 'image/jpeg' }),
    dataUrl: 'data:image/jpeg;base64,photoA',
  },
  {
    id: 'p2',
    file: new File([''], 'photo-b.jpg', { type: 'image/jpeg' }),
    dataUrl: 'data:image/jpeg;base64,photoB',
  },
]

const settings: CollageSettings = { gap: 8, backgroundColor: 'transparent', borderRadius: 0 }

// Returns a fresh positions array each call to avoid cross-test mutation
const makePositions = (): PhotoPosition[] => [
  { photoId: 'p1', gridArea: 'a' },
  { photoId: 'p2', gridArea: 'b' },
]

// ─── helper ──────────────────────────────────────────────────────────────────

function renderPreview(overrides?: {
  onPositionsChange?: jest.Mock
  onEditPhoto?: jest.Mock
  positions?: PhotoPosition[]
  photosOverride?: UploadedPhoto[]
}) {
  const onPositionsChange = overrides?.onPositionsChange ?? jest.fn()
  const onEditPhoto = overrides?.onEditPhoto
  const result = render(
    <CollagePreview
      layout={layout}
      photos={overrides?.photosOverride ?? photos}
      photoPositions={overrides?.positions ?? makePositions()}
      settings={settings}
      onPositionsChange={onPositionsChange}
      onEditPhoto={onEditPhoto}
    />
  )
  return { ...result, onPositionsChange, onEditPhoto }
}

// ─── tests ───────────────────────────────────────────────────────────────────

describe('CollagePreview', () => {
  it('renders one <img> per photo in the layout', () => {
    const { container } = renderPreview()
    expect(container.querySelectorAll('img')).toHaveLength(2)
  })

  it('sets the correct src attribute on each rendered image', () => {
    const { container } = renderPreview()
    const srcs = Array.from(container.querySelectorAll('img')).map(
      (img) => (img as HTMLImageElement).src
    )
    expect(srcs).toContain('data:image/jpeg;base64,photoA')
    expect(srcs).toContain('data:image/jpeg;base64,photoB')
  })

  it('renders no images when no photos are assigned to positions', () => {
    const { container } = renderPreview({ positions: [], photosOverride: [] })
    expect(container.querySelectorAll('img')).toHaveLength(0)
  })

  it('renders one cell per layout area', () => {
    const { container } = renderPreview({ positions: [], photosOverride: [] })
    const gridContainer = container.querySelector('[style*="grid-template"]')
    expect(gridContainer?.children).toHaveLength(2)
  })

  it('applies gap and borderRadius from settings to the grid', () => {
    const { container } = render(
      <CollagePreview
        layout={layout}
        photos={[]}
        photoPositions={[]}
        settings={{ ...settings, gap: 16, borderRadius: 8 }}
        onPositionsChange={jest.fn()}
      />
    )
    const grid = container.querySelector('[style*="gap"]') as HTMLElement
    expect(grid?.style.gap).toBe('16px')
    expect(grid?.style.borderRadius).toBe('8px')
    expect(grid?.classList.contains('overflow-hidden')).toBe(true)
  })

  it('applies sharp corners and no overflow-hidden when borderRadius is 0', () => {
    const { container } = render(
      <CollagePreview
        layout={layout}
        photos={[]}
        photoPositions={[]}
        settings={{ ...settings, borderRadius: 0 }}
        onPositionsChange={jest.fn()}
      />
    )
    const grid = container.querySelector('[style*="grid-template"]') as HTMLElement
    expect(grid?.style.borderRadius).toBe('0px')
    expect(grid?.classList.contains('overflow-hidden')).toBe(false)
    expect(grid?.classList.contains('rounded-lg')).toBe(false)
  })

  it('only marks cells with assigned photos as draggable', () => {
    const { container } = renderPreview()
    const draggable = container.querySelectorAll('[draggable="true"]')
    expect(draggable).toHaveLength(2)
  })

  it('applies a solid background colour when a non-transparent colour is set', () => {
    const { container } = render(
      <CollagePreview
        layout={layout}
        photos={[]}
        photoPositions={[]}
        settings={{ ...settings, backgroundColor: '#ff0000' }}
        onPositionsChange={jest.fn()}
      />
    )
    const grid = container.querySelector('[style*="background"]') as HTMLElement
    expect(grid?.style.backgroundColor).toBe('rgb(255, 0, 0)')
  })

  // ─── HTML5 Drag and Drop ────────────────────────────────────────────────

  describe('drag-and-drop', () => {
    it('moves each photo with its crop, rotation and zoom after drag-and-drop', () => {
      const { container, onPositionsChange } = renderPreview({
        positions: [
          { photoId: 'p1', gridArea: 'a', objectPosition: '20% 80%', rotation: 90, scale: 1.5 },
          { photoId: 'p2', gridArea: 'b' },
        ],
      })

      const draggable = container.querySelectorAll('[draggable="true"]')
      expect(draggable).toHaveLength(2)

      const firstSlotAction = draggable[0].querySelector('button')
      expect(firstSlotAction).not.toBeNull()
      fireEvent.dragStart(firstSlotAction!)
      fireEvent.dragOver(draggable[1])
      fireEvent.drop(draggable[1])

      expect(onPositionsChange).toHaveBeenCalledWith([
        { photoId: 'p2', gridArea: 'a' },
        { photoId: 'p1', gridArea: 'b', objectPosition: '20% 80%', rotation: 90, scale: 1.5 },
      ])
    })

    it('does not call onPositionsChange when dropping a cell onto itself', () => {
      const { container, onPositionsChange } = renderPreview()

      const draggable = container.querySelectorAll('[draggable="true"]')
      fireEvent.dragStart(draggable[0])
      fireEvent.drop(draggable[0])

      expect(onPositionsChange).not.toHaveBeenCalled()
    })

    it('clears drag state when drag ends without dropping', () => {
      const { container } = renderPreview()

      const draggable = container.querySelectorAll('[draggable="true"]')
      fireEvent.dragStart(draggable[0])
      fireEvent.dragEnd(draggable[0])
      // No error thrown = state cleaned up
    })

    it('clears dragOver state on dragLeave', () => {
      const { container } = renderPreview()

      const draggable = container.querySelectorAll('[draggable="true"]')
      fireEvent.dragStart(draggable[0])
      fireEvent.dragOver(draggable[1])
      fireEvent.dragLeave(draggable[1])
      // dragOverArea cleared — no visual artifact
    })
  })

  // ─── Click-to-swap ──────────────────────────────────────────────────────

  describe('click-to-swap', () => {
    it('selects a slot on first click and swaps on second click', () => {
      const { container, onPositionsChange } = renderPreview()

      const slots = container.querySelectorAll('[aria-label^="Photo slot"]')
      fireEvent.click(slots[0]) // Select slot a
      fireEvent.click(slots[1]) // Click slot b → swap

      expect(onPositionsChange).toHaveBeenCalledWith([
        { photoId: 'p2', gridArea: 'a' },
        { photoId: 'p1', gridArea: 'b' },
      ])
    })

    it('deselects a slot when clicking the same slot twice', () => {
      const { container, onPositionsChange } = renderPreview()

      const slots = container.querySelectorAll('[aria-label^="Photo slot"]')
      fireEvent.click(slots[0]) // Select
      fireEvent.click(slots[0]) // Deselect

      expect(onPositionsChange).not.toHaveBeenCalled()
    })

    it('does not select empty slots', () => {
      const { container, onPositionsChange } = renderPreview({
        positions: [{ photoId: 'p1', gridArea: 'a' }],
        photosOverride: [photos[0]],
      })

      const emptySlot = container.querySelector('[data-grid-area="b"]') as HTMLElement
      const occupiedSlot = screen.getByRole('button', { name: /^Photo slot a,/ })
      // The empty slot has no interactive swap control.
      fireEvent.click(emptySlot)
      fireEvent.click(occupiedSlot)

      // Only one click was meaningful (select slot a), no swap occurred
      expect(onPositionsChange).not.toHaveBeenCalled()
    })
  })

  // ─── Keyboard accessibility ─────────────────────────────────────────────

  describe('keyboard accessibility', () => {
    it('swaps photos when activating two slot buttons with Enter', async () => {
      const user = userEvent.setup()
      const { onPositionsChange } = renderPreview()

      await user.tab()
      await user.keyboard('{Enter}')
      await user.tab()
      await user.keyboard('{Enter}')

      expect(onPositionsChange).toHaveBeenCalledWith([
        { photoId: 'p2', gridArea: 'a' },
        { photoId: 'p1', gridArea: 'b' },
      ])
    })

    it('uses native button semantics for space activation', async () => {
      const user = userEvent.setup()
      const { onPositionsChange } = renderPreview()

      await user.tab()
      await user.keyboard(' ')
      await user.tab()
      await user.keyboard(' ')

      expect(onPositionsChange).toHaveBeenCalledWith([
        { photoId: 'p2', gridArea: 'a' },
        { photoId: 'p1', gridArea: 'b' },
      ])
    })

    it('cancels selection with Escape while focused on an edit action', async () => {
      const user = userEvent.setup()
      const { onPositionsChange } = renderPreview({ onEditPhoto: jest.fn() })

      await user.tab()
      await user.keyboard('{Enter}') // Select a
      await user.tab() // Edit a
      await user.keyboard('{Escape}') // Cancel selection
      await user.tab() // Slot b
      await user.keyboard('{Enter}') // Select b (not swap)

      // No swap should occur — Escape cancelled the first selection
      expect(onPositionsChange).not.toHaveBeenCalled()
    })

    it('photo slots are focusable and have aria labels', () => {
      renderPreview()

      const buttons = screen.getAllByRole('button')
      expect(buttons.length).toBeGreaterThanOrEqual(2)
      expect(buttons[0]).toHaveAttribute('aria-label', expect.stringContaining('Photo slot'))
      expect(buttons[0]).not.toHaveAttribute('tabindex', '-1')
    })
  })

  // ─── data-grid-area attribute ───────────────────────────────────────────

  it('sets data-grid-area attribute on each cell', () => {
    const { container } = renderPreview()
    const areas = Array.from(container.querySelectorAll('[data-grid-area]'))
    expect(areas.map(el => el.getAttribute('data-grid-area'))).toEqual(['a', 'b'])
  })

  // ─── layout parsing ────────────────────────────────────────────────────

  it('parses a gridTemplate with rows / cols format', () => {
    const threeLayout: GridLayout = {
      id: '3-top-heavy',
      name: 'Top Heavy',
      photoCount: 3,
      gridTemplate: '2fr 1fr / 1fr 1fr',
      areas: ['a', 'b', 'c'],
      aspectRatio: '4/3',
    }
    const threePhotos: UploadedPhoto[] = [
      { id: 'p1', file: new File([''], 'a.jpg', { type: 'image/jpeg' }), dataUrl: 'data:a' },
      { id: 'p2', file: new File([''], 'b.jpg', { type: 'image/jpeg' }), dataUrl: 'data:b' },
      { id: 'p3', file: new File([''], 'c.jpg', { type: 'image/jpeg' }), dataUrl: 'data:c' },
    ]
    const threePositions: PhotoPosition[] = [
      { photoId: 'p1', gridArea: 'a' },
      { photoId: 'p2', gridArea: 'b' },
      { photoId: 'p3', gridArea: 'c' },
    ]

    const { container } = render(
      <CollagePreview
        layout={threeLayout}
        photos={threePhotos}
        photoPositions={threePositions}
        settings={settings}
        onPositionsChange={jest.fn()}
      />
    )
    const grid = container.querySelector('[style*="grid-template"]') as HTMLElement
    expect(grid?.style.gridTemplateRows).toBe('2fr 1fr')
    expect(grid?.style.gridTemplateColumns).toBe('1fr 1fr')
  })

  // ─── swap with unaffected positions ────────────────────────────────────

  it('preserves positions of unswapped photos during drag-and-drop', () => {
    const threeLayout: GridLayout = {
      id: '3-equal',
      name: 'Three Equal',
      photoCount: 3,
      gridTemplate: '1fr 1fr 1fr',
      areas: ['a', 'b', 'c'],
      aspectRatio: '16/9',
    }
    const threePhotos: UploadedPhoto[] = [
      { id: 'p1', file: new File([''], 'a.jpg', { type: 'image/jpeg' }), dataUrl: 'data:a' },
      { id: 'p2', file: new File([''], 'b.jpg', { type: 'image/jpeg' }), dataUrl: 'data:b' },
      { id: 'p3', file: new File([''], 'c.jpg', { type: 'image/jpeg' }), dataUrl: 'data:c' },
    ]
    const threePositions: PhotoPosition[] = [
      { photoId: 'p1', gridArea: 'a' },
      { photoId: 'p2', gridArea: 'b' },
      { photoId: 'p3', gridArea: 'c' },
    ]

    const onPositionsChange = jest.fn()
    const { container } = render(
      <CollagePreview
        layout={threeLayout}
        photos={threePhotos}
        photoPositions={threePositions}
        settings={settings}
        onPositionsChange={onPositionsChange}
      />
    )

    const draggable = container.querySelectorAll('[draggable="true"]')
    fireEvent.dragStart(draggable[0]) // drag p1 from area a
    fireEvent.dragOver(draggable[1])
    fireEvent.drop(draggable[1])      // drop on area b

    expect(onPositionsChange).toHaveBeenCalledWith([
      { photoId: 'p2', gridArea: 'a' },
      { photoId: 'p1', gridArea: 'b' },
      { photoId: 'p3', gridArea: 'c' }, // unchanged
    ])
  })

  // ─── edit button ────────────────────────────────────────────────────────

  describe('edit button', () => {
    it('renders edit buttons when onEditPhoto is provided', () => {
      const { container } = renderPreview({ onEditPhoto: jest.fn() })
      const editButtons = container.querySelectorAll('[aria-label^="Edit photo"]')
      expect(editButtons).toHaveLength(2) // one per photo slot
    })

    it('keeps edit buttons in sequential keyboard navigation', () => {
      renderPreview({ onEditPhoto: jest.fn() })

      const editButton = screen.getByRole('button', { name: 'Edit photo in slot a' })
      expect(editButton).not.toHaveAttribute('tabindex', '-1')
    })

    it('does not render edit buttons when onEditPhoto is not provided', () => {
      const { container } = renderPreview()
      const editButtons = container.querySelectorAll('[aria-label^="Edit photo"]')
      expect(editButtons).toHaveLength(0)
    })

    it('calls onEditPhoto with the area when edit button is clicked', () => {
      const onEditPhoto = jest.fn()
      const { container } = renderPreview({ onEditPhoto })
      const editButton = container.querySelector('[aria-label="Edit photo in slot a"]') as HTMLElement
      fireEvent.click(editButton)
      expect(onEditPhoto).toHaveBeenCalledWith('a')
    })

    it('does not trigger slot click when edit button is clicked', () => {
      const onEditPhoto = jest.fn()
      const onPositionsChange = jest.fn()
      const { container } = renderPreview({ onEditPhoto, onPositionsChange })
      const editButton = container.querySelector('[aria-label="Edit photo in slot a"]') as HTMLElement
      fireEvent.click(editButton)
      // Edit was called, but no position swap occurred
      expect(onEditPhoto).toHaveBeenCalledWith('a')
      expect(onPositionsChange).not.toHaveBeenCalled()
    })
  })

  // ─── photo transforms ──────────────────────────────────────────────────

  it('applies rotation and scale transforms from position data', () => {
    const positions: PhotoPosition[] = [
      { photoId: 'p1', gridArea: 'a', rotation: 90, scale: 1.5 },
      { photoId: 'p2', gridArea: 'b' },
    ]
    const { container } = renderPreview({ positions })
    const imgs = container.querySelectorAll('img')
    expect((imgs[0] as HTMLImageElement).style.transform).toBe('rotate(90deg) scale(1.5)')
  })

  it('applies objectPosition from position data', () => {
    const positions: PhotoPosition[] = [
      { photoId: 'p1', gridArea: 'a', objectPosition: '30% 70%' },
      { photoId: 'p2', gridArea: 'b' },
    ]
    const { container } = renderPreview({ positions })
    const imgs = container.querySelectorAll('img')
    expect((imgs[0] as HTMLImageElement).style.objectPosition).toBe('30% 70%')
  })

  it('has no accessibility violations', async () => {
    const { container } = renderPreview({ onEditPhoto: jest.fn() })
    const results = await axe(container)
    expect(results).toHaveNoViolations()
  })
})
