import React, { useState, useEffect, useDeferredValue, startTransition } from 'react';
import {
  listShaders,
  getShader,
  uploadShader,
  updateShaderMetadata,
  rateShader,
  ShaderMetadata
} from '../services/shaderApi';
import './ShaderBrowser.css';
import { getAudioReactiveBadgeLabel } from '../utils/audioReactiveBadge';
import { makesSound, MAKES_SOUND_LABEL, MAKES_SOUND_TITLE } from '../utils/soundShader';
import { isMultipass } from '../utils/multipass';
import { hasGraph } from '../renderer/multipassRegistry';
import { PassBadge } from './PassBadge';
import { useThumbnailManifest } from '../hooks/useThumbnailManifest';
import { ShaderThumbPlaceholder } from './ShaderThumbPlaceholder';

// Local type definitions
interface ShaderMeta extends ShaderMetadata {}

interface CategoryGroup {
  label: string;
  description: string;
  subcategories: string[];
}

// Category hierarchy for UI organization
const CATEGORY_GROUPS: Record<string, CategoryGroup> = {
  interactive: {
    label: '🖱️ Interactive',
    description: 'Mouse and touch-driven effects',
    subcategories: ['interactive']
  },
  generative: {
    label: '✨ Generative',
    description: 'Procedural and algorithmic art',
    subcategories: ['generative', 'simulation']
  },
  distortion: {
    label: '🔮 Distortion',
    description: 'Warp, bend, and transform space',
    subcategories: ['distortion', 'warp']
  },
  image: {
    label: '🖼️ Image',
    description: 'Filters, color grading, and adjustments',
    subcategories: ['image', 'filter']
  },
  artistic: {
    label: '🎨 Artistic',
    description: 'Stylized looks and painterly effects',
    subcategories: ['artistic']
  },
  retro: {
    label: '📺 Retro & Glitch',
    description: 'Vintage, analog, and digital corruption',
    subcategories: ['retro-glitch', 'glitch']
  },
  geometric: {
    label: '📐 Geometric',
    description: 'Patterns, tessellation, and shapes',
    subcategories: ['geometric', 'tessellation', 'geometry']
  },
  visual: {
    label: '🎬 Visual Effects',
    description: 'Particles, glow, overlays, and VFX',
    subcategories: ['visual-effects', 'lighting']
  },
  liquid: {
    label: '💧 Liquid',
    description: 'Fluid, water, oil, and viscous effects',
    subcategories: ['liquid']
  },
  other: {
    label: '🔧 Other',
    description: 'Miscellaneous and specialized effects',
    subcategories: ['transition', 'feedback', 'shader', 'reactive']
  }
};

export const ShaderBrowser: React.FC<{
  onSelect: (shader: ShaderMeta, code: string) => void;
  selectedId?: string;
}> = ({ onSelect, selectedId }) => {
  const { manifest } = useThumbnailManifest();
  const [shaders, setShaders] = useState<ShaderMeta[]>([]);
  const [searchText, setSearchText] = useState('');
  const [filter] = useState('');
  const [searchQuery, setSearchQuery] = useState('');
  const [category, setCategory] = useState('');
  const [multipassOnly, setMultipassOnly] = useState(false);
  const [soundOnly, setSoundOnly] = useState(false);
  const [physicsLabOnly, setPhysicsLabOnly] = useState(false);
  const [loading, setLoading] = useState(true);
  const [previewShader, setPreviewShader] = useState<ShaderMeta | null>(null);
  const [previewOpen, setPreviewOpen] = useState(false);
  const [editingId, setEditingId] = useState<string | null>(null);
  const [editDesc, setEditDesc] = useState('');
  const [editTags, setEditTags] = useState('');

  // Defer filter state so the input stays responsive at large list sizes
  const deferredSearchQuery = useDeferredValue(searchQuery);
  const deferredFilter = useDeferredValue(filter);
  const deferredMultipassOnly = useDeferredValue(multipassOnly);
  const deferredSoundOnly = useDeferredValue(soundOnly);
  const deferredPhysicsLabOnly = useDeferredValue(physicsLabOnly);

  useEffect(() => {
    void loadShaders();
  }, [category]);

  useEffect(() => {
    const timer = window.setTimeout(() => setSearchQuery(searchText), 250);
    return () => window.clearTimeout(timer);
  }, [searchText]);

  const loadShaders = async () => {
    setLoading(true);
    try {
      const data = await listShaders();
      setShaders(data);
    } catch (err) {
      console.error('Failed to load shaders:', err);
    }
    setLoading(false);
  };

  const handleRate = async (shaderId: string, stars: number, e: React.MouseEvent) => {
    e.stopPropagation();
    try {
      await rateShader(shaderId, stars);
      // Refresh the list to reflect the new aggregate rating
      const newData = await listShaders();
      const updatedShader = newData.find(s => s.id === shaderId);
      if (updatedShader) {
        setShaders(prev => prev.map(s => s.id === shaderId ? updatedShader : s));
      }
    } catch (err) {
      console.error('Rating failed:', err);
    }
  };

  const startEdit = (shader: ShaderMeta) => {
    setEditingId(shader.id);
    setEditDesc(shader.description);
    setEditTags(shader.tags.join(', '));
  };

  const saveEdit = async (shaderId: string) => {
    try {
      await updateShaderMetadata(shaderId, {
        description: editDesc, 
        tags: editTags.split(',').map(t => t.trim()).filter(Boolean)
      });
      // Fetch updated list to get the new metadata
      const newData = await listShaders();
      const updatedShader = newData.find(s => s.id === shaderId);
      if (updatedShader) {
        setShaders(prev => prev.map(s => s.id === shaderId ? updatedShader : s));
      }
      setEditingId(null);
    } catch (err) {
      console.error('Update failed:', err);
    }
  };

  const handleSelect = async (shader: ShaderMeta) => {
    try {
      const { content: code } = await getShader(shader.id);
      onSelect(shader, code);
    } catch (err) {
      console.error('Failed to load shader code:', err);
    }
  };

  const handleUpload = async (e: React.ChangeEvent<HTMLInputElement>) => {
    if (!e.target.files?.[0]) return;
    const file = e.target.files[0];
    const name = prompt('Shader name:') || file.name.replace('.wgsl', '');
    const desc = prompt('Description:') || '';
    const tags = prompt('Tags (comma-separated):') || '';
    try {
      await uploadShader(
        file,
        name,
        'user', // author
        desc,
        tags
      );
      void loadShaders();
    } catch (err) {
      alert('Upload failed: ' + err);
    }
  };

  const resolveThumbUrl = (shader: ShaderMeta): string | null => {
    if (shader.thumbnail_url) return shader.thumbnail_url;
    const entry = manifest[shader.id];
    if (entry?.thumbnail_url) return `./${entry.thumbnail_url}`;
    return null;
  };

  const inferCategory = (shader: ShaderMeta): string | undefined => {
    const tag = shader.tags?.find(t =>
      ['generative', 'simulation', 'distortion', 'image', 'artistic'].includes(t),
    );
    return tag;
  };

  const filteredShaders = shaders.filter(s => {
    const query = deferredSearchQuery || deferredFilter;
    const matchesSearch = !query || (
      s.name.toLowerCase().includes(query.toLowerCase()) ||
      s.description.toLowerCase().includes(query.toLowerCase()) ||
      s.tags.some(t => t.toLowerCase().includes(query.toLowerCase()))
    );
    const matchesMultipass = !deferredMultipassOnly || isMultipass(s.id);
    const matchesPhysicsLab = !deferredPhysicsLabOnly || hasGraph(s.id);
    const matchesSound = !deferredSoundOnly || makesSound(s);
    return matchesSearch && matchesMultipass && matchesSound && matchesPhysicsLab;
  });

  return (
    <div className="shader-browser">
      <div className="shader-filters">
        <input 
          type="text" 
          placeholder="Search shaders..." 
          value={searchText}
          onChange={e => setSearchText(e.target.value)}
          className="shader-search"
        />
        <select 
          value={category} 
          onChange={e => setCategory(e.target.value)}
          className="shader-category"
          title={category ? CATEGORY_GROUPS[category]?.description || 'Select a category' : 'All shader categories'}
        >
          <option value="">All Categories ({shaders.length} shaders)</option>
          {Object.entries(CATEGORY_GROUPS).map(([key, group]) => (
            <option key={key} value={key}>
              {group.label}
            </option>
          ))}
        </select>
        <button
          className={`shader-filter-chip ${multipassOnly ? 'active' : ''}`}
          onClick={() => startTransition(() => setMultipassOnly(v => !v))}
          title="Show only multipass shaders"
        >
          ◈ Multipass
        </button>
        <button
          className={`shader-filter-chip ${physicsLabOnly ? 'active' : ''}`}
          onClick={() => startTransition(() => setPhysicsLabOnly(v => !v))}
          title="Show only Tier C GraphRunner Physics Lab stacks"
        >
          Physics Lab
        </button>
        <button
          className={`shader-filter-chip ${soundOnly ? 'active' : ''}`}
          onClick={() => startTransition(() => setSoundOnly(v => !v))}
          aria-pressed={soundOnly}
          title="Show only shaders that make sound"
        >
          {MAKES_SOUND_LABEL}
        </button>
        <label className="shader-upload-btn">
          Upload .wgsl
          <input type="file" accept=".wgsl" onChange={handleUpload} hidden />
        </label>
      </div>

      <div className="shader-list">
        {loading ? (
          <div className="shader-loading">Loading shaders...</div>
        ) : filteredShaders.length === 0 ? (
          <div className="shader-empty">No shaders found</div>
        ) : (
          filteredShaders.map(shader => {
            const audioBadge = getAudioReactiveBadgeLabel(shader);
            const thumbUrl = resolveThumbUrl(shader);
            return (
            <div 
              key={shader.id}
              className={`shader-card ${selectedId === shader.id ? 'selected' : ''}`}
              onClick={() => handleSelect(shader)}
            >
              <PassBadge shaderId={shader.id} />
              {audioBadge ? (
                <span className="shader-audio-badge" title="Audio-reactive param mappings verified">
                  {audioBadge}
                </span>
              ) : null}
              {makesSound(shader) ? (
                <span className="shader-sound-badge" title={MAKES_SOUND_TITLE}>{MAKES_SOUND_LABEL}</span>
              ) : null}
              {thumbUrl ? (
                <div className="shader-card-thumb-wrap">
                  <img src={thumbUrl} alt={shader.name} className="shader-card-thumb" />
                </div>
              ) : (
                <div className="shader-card-thumb-wrap">
                  <ShaderThumbPlaceholder
                    name={shader.name}
                    category={inferCategory(shader)}
                    className="shader-browser-thumb-placeholder"
                  />
                </div>
              )}

              <div className="shader-header">
                <h4>{shader.name}</h4>
                <div className="shader-stars">
                  {'★'.repeat(Math.round(shader.stars || shader.rating || 0))}
                  {'☆'.repeat(5 - Math.round(shader.stars || shader.rating || 0))}
                </div>
              </div>
              
              {editingId === shader.id ? (
                <div className="shader-edit-form" onClick={e => e.stopPropagation()}>
                  <textarea 
                    value={editDesc}
                    onChange={e => setEditDesc(e.target.value)}
                    placeholder="Edit description..."
                    rows={3}
                  />
                  <input 
                    value={editTags}
                    onChange={e => setEditTags(e.target.value)}
                    placeholder="Edit tags (comma-separated)..."
                  />
                  <div className="shader-edit-buttons">
                    <button onClick={() => saveEdit(shader.id)}>Save</button>
                    <button onClick={() => setEditingId(null)}>Cancel</button>
                  </div>
                </div>
              ) : (
                <>
                  <p className="shader-description">{shader.description}</p>
                  <div className="shader-tags">
                    {shader.tags.map(tag => (
                      <span key={tag} className="shader-tag">{tag}</span>
                    ))}
                  </div>
                  <button 
                    className="shader-edit-btn" 
                    onClick={e => { e.stopPropagation(); startEdit(shader); }}
                  >
                    Edit
                  </button>
                </>
              )}
              
              <div className="shader-rate" onClick={e => e.stopPropagation()}>
                <span>Rate:</span>
                {[1, 2, 3, 4, 5].map(star => (
                  <button 
                    key={star}
                    className="shader-star-btn"
                    onClick={e => handleRate(shader.id, star, e)}
                  >
                    {star}★
                  </button>
                ))}
              </div>
              <button
                className="shader-preview-btn"
                onClick={e => { e.stopPropagation(); setPreviewShader(shader); setPreviewOpen(true); }}
              >
                Preview
              </button>
            </div>
          );
          })
        )}
      </div>
      {previewOpen && previewShader && (
        <PreviewModal
          shader={previewShader}
          thumbUrl={resolveThumbUrl(previewShader)}
          category={inferCategory(previewShader)}
          onClose={() => setPreviewOpen(false)}
        />
      )}
    </div>
  );
};

const PreviewModal: React.FC<{
  shader: ShaderMeta;
  thumbUrl: string | null;
  category?: string;
  onClose: () => void;
}> = ({ shader, thumbUrl, category, onClose }) => (
  <div className="shader-preview-backdrop" onClick={onClose}>
    <div className="shader-preview-modal" onClick={e => e.stopPropagation()}>
      <button className="modal-close" onClick={onClose}>×</button>
      <div className="shader-preview-grid">
        <section className="preview-card preview-thumb">
          <h3>{shader.name}</h3>
          {thumbUrl ? (
            <img src={thumbUrl} alt={shader.name} />
          ) : (
            <ShaderThumbPlaceholder name={shader.name} category={category} />
          )}
          <p>{shader.description}</p>
        </section>
        <section className="preview-card preview-live">
          <h3>Live WebGPU renderer</h3>
          <div className="live-preview-placeholder">
            <span>Live preview canvas</span>
          </div>
          <p>Thumbnail and live preview are shown side-by-side to help evaluate shader art and performance.</p>
        </section>
      </div>
    </div>
  </div>
);
