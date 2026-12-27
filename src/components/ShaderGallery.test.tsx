import type { MockedFunction } from 'vitest';
import { fireEvent, render, screen } from '@testing-library/react';
import { ShaderGallery } from './ShaderGallery';
import { useSemanticShaderSearch } from '../hooks/useSemanticShaderSearch';

vi.mock('../hooks/useThumbnailManifest', () => ({
  useThumbnailManifest: () => ({
    manifest: { halftone: { thumbnail_url: 'thumbnails/halftone.png' } },
    loading: false,
    hasThumbnail: (id: string) => id === 'halftone',
    hasHealthyThumbnail: (id: string) => id === 'halftone',
  }),
}));

vi.mock('../hooks/useSemanticShaderSearch', () => ({
  useSemanticShaderSearch: vi.fn(() => ({ status: 'off', hits: null })),
}));

const mockSemantic = useSemanticShaderSearch as MockedFunction<typeof useSemanticShaderSearch>;

beforeAll(() => {
  (global as unknown as { IntersectionObserver: unknown }).IntersectionObserver = class {
    observe() {}
    disconnect() {}
  };
});

const options = [
  { id: 'halftone', name: 'Retro Halftone', coordinate: null, category: 'retro-glitch' },
  { id: 'ferrofluid-spikes', name: 'Ferrofluid Spikes', coordinate: null, category: 'simulation' },
  { id: 'plasma', name: 'Plasma', coordinate: null, category: 'generative' },
];

function names() {
  return screen.queryAllByText(/Halftone|Ferrofluid|Plasma/, { selector: '.shader-gallery-name' }).map(n => n.textContent);
}

describe('ShaderGallery search', () => {
  beforeEach(() => mockSemantic.mockReturnValue({ status: 'off', hits: null }));

  it('uses the substring filter when no semantic hits are available', () => {
    render(<ShaderGallery options={options} onSelect={vi.fn()} onClose={vi.fn()} />);
    fireEvent.change(screen.getByPlaceholderText('Search shaders...'), { target: { value: 'ferro' } });
    expect(names()).toEqual(['Ferrofluid Spikes']);
  });

  it('orders results by semantic rank, boosting ids with a healthy thumbnail', () => {
    mockSemantic.mockReturnValue({
      status: 'ready',
      hits: [
        { id: 'plasma', score: 0.4 },
        { id: 'halftone', score: 0.3 },
      ],
    });
    render(<ShaderGallery options={options} onSelect={vi.fn()} onClose={vi.fn()} />);
    // halftone (healthy thumb) outranks plasma despite the lower CLIP score
    expect(names()).toEqual(['Retro Halftone', 'Plasma']);
  });

  it('dev "Needs thumb" filter hides shaders with a healthy thumbnail', () => {
    render(<ShaderGallery options={options} onSelect={vi.fn()} onClose={vi.fn()} />);
    fireEvent.click(screen.getByLabelText('Needs thumb'));
    expect(names()).toEqual(['Ferrofluid Spikes', 'Plasma']);
  });
});

describe('ShaderGallery sound', () => {
  beforeEach(() => mockSemantic.mockReturnValue({ status: 'off', hits: null }));
  const withSound = [...options, { id: 'tone', name: 'Plasma Tone', coordinate: null, category: 'visual-effects', makesSound: true }];

  it('marks the shaders that make sound and filters by them', () => {
    render(<ShaderGallery options={withSound} onSelect={vi.fn()} onClose={vi.fn()} />);
    expect(screen.getAllByText('🔊 Sound')).toHaveLength(1);
    fireEvent.click(screen.getByLabelText('Makes sound'));
    expect(names()).toEqual(['Plasma Tone']);
    expect(screen.getByText('1 shader (makes sound)')).toBeTruthy();
  });

  it('offers no filter when nothing in the list makes sound', () => {
    render(<ShaderGallery options={options} onSelect={vi.fn()} onClose={vi.fn()} />);
    expect(screen.queryByLabelText('Makes sound')).toBeNull();
  });
});
