import { SlotParams } from '../renderer/types';

export const WEBCAM_FUN_SHADERS = [
    'liquid', 'liquid-chrome-ripple', 'liquid-rainbow', 'liquid-swirl',
    'neon-pulse', 'neon-edge-pulse', 'neon-fluid-warp', 'neon-warp',
    'vortex', 'vortex-distortion', 'vortex-warp', 'chroma-vortex',
    'distortion', 'chromatic-folds', 'holographic-projection', 'cyber-glitch-hologram',
    'kaleidoscope', 'kaleido-scope', 'fractal-kaleidoscope', 'astral-kaleidoscope',
    'rgb-fluid', 'rgb-ripple-distortion', 'rgb-shift-brush',
    'pixel-sorter', 'pixel-sort-glitch', 'ascii-shockwave',
    'magnetic-field', 'magnetic-pixels', 'magnetic-rgb'
];

export const DEPTH_MODEL_ID = 'Xenova/dpt-hybrid-midas';

// ═══════════════════════════════════════════════════════════════════════════════
//  API Endpoints
// ═══════════════════════════════════════════════════════════════════════════════

// VPS Storage Manager (Contabo) - PRIMARY STORAGE
// Using HTTPS domain: storage.noahcohn.com
// NOTE: API backend runs on port 8000, nginx should proxy 443→8000
export const STORAGE_VPS_HOST = process.env.REACT_APP_STORAGE_VPS_HOST || 'storage.noahcohn.com';
export const STORAGE_VPS_PORT = process.env.REACT_APP_STORAGE_VPS_PORT || '443';
export const STORAGE_VPS_URL = process.env.REACT_APP_STORAGE_VPS_URL || `https://${STORAGE_VPS_HOST}/webhook`;
export const STORAGE_API_URL = process.env.REACT_APP_STORAGE_API_URL || `https://${STORAGE_VPS_HOST}`;

// API_BASE_URL now points to VPS (was HuggingFace)
export const API_BASE_URL = process.env.REACT_APP_API_BASE_URL || `https://${STORAGE_VPS_HOST}`;

// API endpoints now use VPS - All endpoints operational!
export const SHADER_WGSL_URL = `${STORAGE_API_URL}/api/shaders`;
export const IMAGE_MANIFEST_URL = import.meta.env.VITE_IMAGE_MANIFEST_URL || `${STORAGE_API_URL}/api/images`;
export const AUDIO_MANIFEST_URL = import.meta.env.VITE_AUDIO_MANIFEST_URL || `${STORAGE_API_URL}/api/songs?type=audio`;
export const VIDEO_MANIFEST_URL = import.meta.env.VITE_VIDEO_MANIFEST_URL || `${STORAGE_API_URL}/api/songs?type=video`;
export const MEDIA_MANIFEST_URL = `${STORAGE_API_URL}/api/songs`;

// Shader ratings API
export const SHADER_RATINGS_URL = `${STORAGE_API_URL}/api/shaders`;

// Legacy endpoints (backward compatible)
export const LEGACY_IMAGE_URL = `${STORAGE_API_URL}/api/songs?type=image`;

// Static Nginx file server (for retrieving saved files)
// NOTE: storage.1ink.us is currently a parked DreamHost domain and not serving files.
// The deployed app at test.1ink.us/image_video_effects/ includes the shaders.
// If you fix the storage.1ink.us subdomain in DreamHost, switch this back.
export const STATIC_NGINX_URL = process.env.REACT_APP_STATIC_NGINX_URL || 'https://storage.1ink.us';

// Shader files URL pattern (WGSL files are served from the app build path)
// Default points to test.1ink.us where the deployed build lives.
export const SHADER_FILES_URL = process.env.REACT_APP_SHADER_FILES_URL || 'https://test.1ink.us/image_video_effects/shaders';

// Configurable base URL for shader file resolution.
// Default now uses the deployed app path since storage.1ink.us is parked.
// Override with REACT_APP_SHADER_FILES_BASE_URL for local dev or staging.
export const SHADER_FILES_BASE_URL = process.env.REACT_APP_SHADER_FILES_BASE_URL || 'https://test.1ink.us/image_video_effects/';

// Storage writes are authorized by a short-lived upload token that storage_manager
// issues (POST {STORAGE_VPS_URL}/upload-token). No signing secret is ever shipped
// to the browser — anything inlined here is readable from the bundle.

// Media (images / videos) base URL. Relative paths in public/image_manifest.json
// (e.g. "images/x.jpg", "videos/y.mp4") are resolved against this.
// Moved off the Google Cloud Storage bucket (my-sd35-space-images-2025).
// NOTE: the directory really is spelled "ouputs" on the server.
export const LOCAL_MANIFEST_URL = './image_manifest.json';
export const MEDIA_BASE_URL = (
    import.meta.env.VITE_MEDIA_BASE_URL ||
    'https://storage.1ink.us/image-effects/ouputs/alternate_pixelocity_assets'
).replace(/\/+$/, '');

// By default images/videos come only from the static manifest + MEDIA_BASE_URL, so the
// catalog is deterministic and independent of what the storage.noahcohn.com API lists
// (its /api/songs?type=video can include other videos on the VPS).
// Set VITE_USE_STORAGE_API_MEDIA=true to merge the API listings back in as the primary source.
export const USE_STORAGE_API_MEDIA = import.meta.env.VITE_USE_STORAGE_API_MEDIA === 'true';
export const IMAGE_SUGGESTIONS_URL = '/image_suggestions.md';

// ═══════════════════════════════════════════════════════════════════════════════
//  Fallback Content
// ═══════════════════════════════════════════════════════════════════════════════

export const FALLBACK_IMAGES = [
    'https://images.unsplash.com/photo-1618005182384-a83a8bd57fbe?q=80&w=2564&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?q=80&w=2568&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1550684848-fac1c5b4e853?q=80&w=2670&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1534447677768-be436bb09401?q=80&w=2694&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1475924156734-496f6cac6ec1?q=80&w=2670&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1614850523060-8da1d56ae167?q=80&w=2670&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1605218427306-633ba8546381?q=80&w=2669&auto=format&fit=crop'
];

export const FALLBACK_VIDEOS = [
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ElephantsDream.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerEscapes.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerFun.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerJoyrides.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerMeltdowns.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/Sintel.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/SubaruOutbackOnStreetAndDirt.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/TearsOfSteel.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/VolkswagenGTIReview.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/WeAreGoingOnBullrun.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/WhatCarCanYouGetForAGrand.mp4'
];

export const DEFAULT_SLOT_PARAMS: SlotParams = {
    zoomParam1: 0.99,
    zoomParam2: 1.01,
    zoomParam3: 0.5,
    zoomParam4: 0.5,
    lightStrength: 1.0,
    ambient: 0.2,
    normalStrength: 0.1,
    fogFalloff: 4.0,
    depthThreshold: 0.5,
};

export { INTERNAL_RENDER_RESOLUTION } from './performancePolicy';

// ═══════════════════════════════════════════════════════════════════════════════
//  Storage Configuration
// ═══════════════════════════════════════════════════════════════════════════════

export const STORAGE_CONFIG = {
    // Maximum file size for uploads (in MB)
    maxFileSize: 50,
    
    // Supported image formats
    imageFormats: ['.jpg', '.jpeg', '.png', '.webp', '.gif'],
    
    // Supported video formats
    videoFormats: ['.mp4', '.webm', '.mov'],
    
    // Supported shader formats
    shaderFormats: ['.wgsl', '.glsl'],
    
    // Retry configuration
    retryAttempts: 3,
    retryDelay: 1000,
    
    // Operation timeout (ms)
    timeout: 30000,
};

// ═══════════════════════════════════════════════════════════════════════════════
//  Feature Flags
// ═══════════════════════════════════════════════════════════════════════════════

export const DEFAULT_B3HD_SEGMENT_LENGTH = 10;
export const DEFAULT_B3HD_INTERVAL_SECONDS = 0;

export const FEATURES = {
    enableVPSStorage: true,
    enableRatings: true,
    enableFTPBackup: true,
    enableOfflineMode: false,
};
