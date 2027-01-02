// ═══════════════════════════════════════════════════════════════════
//  Aerogel Smoke HDR
//  Category: advanced-hybrid
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-21, 2027-01-01
//  Ideas: Rayleigh lambda^-4 chromatic extinction (§12.2F); phase functions toward a lamp, HG + Rayleigh lobe (§12.2F); energy-conserving bloom (§12.2F)
//  Ideas (2027-01-01): wisps; Cherenkov rings; lamp corona
//  A packing: raw sim state (rho, energy, vel.xy), texel (0,0) = ownership mark; ACES on writeTexture only
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
fn aces(x:vec3f)->vec3f{let a=2.51;let b=0.03;let c=2.43;let d=0.59;let e=0.14;return clamp((x*(a*x+vec3f(b)))/(x*(c*x+vec3f(d))+vec3f(e)),vec3f(0.0),vec3f(1.0));}
// Texel (0,0) holds this mark instead of smoke. No density is ever -4.5, so a C that another effect wrote is never
// taken for this file's own smoke: it reads as clear air. A load that lands on the mark takes the texel beside it.
const AEROGEL_MARK = vec4f(-4.5, 8.5, -6.25, 5.75);
var<private> own: bool;
fn stateAt(p:vec2i,d:vec2i)->vec4f{let q=clamp(p,vec2i(0),d-vec2i(1));return select(vec4f(0.0),textureLoad(dataTextureC,select(q,vec2i(1,0),all(q==vec2i(0))),0),own);}
fn hash21(p:vec2f)->f32{return fract(sin(dot(p,vec2f(91.7,271.9)))*43758.5453);}
fn valueNoise(p:vec2f)->f32{
 let i=floor(p);let f=fract(p);let w=f*f*(3.0-2.0*f);
 return mix(mix(hash21(i),hash21(i+vec2f(1.0,0.0)),w.x),mix(hash21(i+vec2f(0.0,1.0)),hash21(i+vec2f(1.0,1.0)),w.x),w.y);
}

// ── Idea (2027-01-01): wisps ──────────────────────────────────────────
// Threads in the smoke, 0..1. Noise is averaged along the flow, which draws it out into threads, and carried with the
// flow. Carried noise shears apart, so there are two copies, each reset while the other one shows.
// p in heights, flow = stored velocity.
fn wisps(p:vec2f,flow:vec2f,time:f32)->f32{
 let along=flow/(length(flow)+0.012);let carry=flow*min(40.0,4.0/max(length(flow),0.0001));var sum=0.0;
 for(var c=0;c<2;c=c+1){
  let clock=time*0.4+f32(c)*0.5;let phase=fract(clock);let reset=vec2f(floor(clock)*7.31+f32(c)*19.7,floor(clock)*3.17);
  let q=p*22.0-carry*(phase-0.5)+reset%vec2f(97.0);var t=0.0;
  for(var k=-2;k<=2;k=k+1){t+=valueNoise(q+along*f32(k)*1.1)+0.5*valueNoise(q*2.3+along*f32(k)*1.9);}
  sum+=t*0.1333*(1.0-abs(2.0*phase-1.0));
 }
 return smoothstep(0.32,0.68,sum);
}

// ── Idea (2027-01-01): Cherenkov rings ────────────────────────────────
// A particle that outruns light in the gel drags a cone of blue light, which lands as a ring of fixed size, made of
// single photons. rel = distance from the crossing in heights, age in seconds.
fn cherenkov(rel:vec2f,age:f32,seed:f32)->f32{
 if(age<0.0||age>2.2){return 0.0;}
 let r=(length(rel)-0.115)/0.0055;
 let photon=hash21(floor(rel*190.0)+vec2f(seed*13.0,seed*7.0));
 return exp(-r*r)*(0.35+1.3*step(0.55,photon))*smoothstep(0.0,0.08,age)*exp(-age*1.9);
}

// ── Idea (2027-01-01): lamp corona ────────────────────────────────────
// Diffraction by many equal grains, (2 J1(x)/x)^2 per colour, with the rings lifted so they can be seen. Red is spread
// widest, which gives the white aureole its brown edge. r = distance from the lamp in heights.
fn corona(r:f32)->vec3f{
 let x=r*vec3f(34.0,40.0,49.0);
 let aureole=exp(-x*x*0.28);
 let c=cos(x-vec3f(2.356));
 return aureole+c*c*smoothstep(vec3f(2.6),vec3f(4.6),x)*0.9*exp(-x*0.22);
}
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid:vec3u){
 let du=textureDimensions(dataTextureC);if(gid.x>=du.x||gid.y>=du.y){return;}let p=vec2i(gid.xy);let d=vec2i(du);let uv=(vec2f(gid.xy)+0.5)/vec2f(du);
 let dt=clamp((1.0 / 60.0),0.0,0.033);let densityGain=0.25+1.8*u.zoom_params.x;let scatter=0.3+2.7*u.zoom_params.y;
 own=all(textureLoad(dataTextureC,vec2i(0),0)==AEROGEL_MARK);
 let light=max(u.zoom_params.z,0.0);let bloom=u.zoom_params.w;let audio=plasmaBuffer[0].xyz;let c=stateAt(p,d);
 // follow-up rescue (same fix as fork C's jelly): sub-pixel semi-Lagrangian back-trace, 4 exact textureLoads blended by hand (no filtering sampler on rgba32float),
 // instead of round(vel*res*dt), whose integer snap + per-axis rounding terraced every plume into rectangles.
 let sp=vec2f(p)-c.zw*vec2f(du)*dt;let i0=vec2i(floor(sp));let fr=sp-floor(sp);
 let adv=mix(mix(stateAt(i0,d),stateAt(i0+vec2i(1,0),d),fr.x),mix(stateAt(i0+vec2i(0,1),d),stateAt(i0+vec2i(1,1),d),fr.x),fr.y);let n=stateAt(p+vec2i(0,1),d);let s=stateAt(p-vec2i(0,1),d);let e=stateAt(p+vec2i(1,0),d);let w=stateAt(p-vec2i(1,0),d);let avg=(n+s+e+w)*0.25;
 var rho=mix(adv.x,avg.x,0.06);var energy=mix(adv.y,avg.y,0.08);var vel=mix(adv.zw,avg.zw,0.05);
 // follow-up rescue: HEAD's rho-gradient swirl (gain 0.22) saturates at every density cliff (steady state ~10x the 2-px difference), pinning velocity there and shearing the rim into
 // axis-aligned facets. Same gain for faint smoke, soft-saturated per-frame injection (max 0.22*0.025) so a cliff cannot drive it.
 let gs=vec2f(n.x-s.x,w.x-e.x);vel+=gs*(0.22*0.025/(0.025+length(gs)))+(vec2f(hash21(vec2f(p)+u.config.x),hash21(vec2f(p.yx)-u.config.x))-0.5)*0.012;
 let aspect=u.config.z/max(u.config.w,1.0);let mp=u.zoom_config.yz;let q=(uv-mp)*vec2f(aspect,1.0);
 let brush=step(0.5,u.zoom_config.w)*exp(-dot(q,q)*190.0);rho+=brush*(0.018+audio.x*0.06)*densityGain;energy+=brush*(0.025+audio.z*0.08)*light;vel+=brush*normalize(q+vec2f(0.0001))*0.05;
 // rescue (Finding 1): HEAD is pass-through until the pointer or a click feeds it. Same brush on autopilot: Lissajous path, 25 % strength, off while the pointer is held.
 let ip=(uv-vec2f(0.5+0.28*sin(u.config.x*0.37),0.6+0.18*sin(u.config.x*0.53+1.3)))*vec2f(aspect,1.0);let idle=(1.0-step(0.5,u.zoom_config.w))*0.25*exp(-dot(ip,ip)*190.0);
 rho+=idle*(0.018+audio.x*0.06)*densityGain;energy+=idle*(0.025+audio.z*0.08)*light;vel+=idle*normalize(ip+vec2f(0.0001))*0.05;
 let clicks=min(u32(max(u.config.y,0.0)),50u);for(var i=0u;i<clicks;i=i+1u){let event=u.ripples[i];let age=u.config.x-event.z;if(age>=0.0&&age<2.3){let cp=event.xy;let cq=(uv-cp)*vec2f(aspect,1.0);let rr=(length(cq)-age*0.15)*48.0;let ring=exp(-rr*rr)*exp(-age*1.2);rho+=ring*(0.015+audio.y*0.04);energy+=ring*(0.02+audio.z*0.06);vel+=normalize(cq+vec2f(0.0001))*ring*0.035;}}
 rho=clamp(rho*exp(-dt*0.24),0.0,2.0);energy=clamp(energy*exp(-dt*0.52),0.0,3.0);vel*=exp(-dt*1.25);vel*=min(1.0,1.0/max(length(vel),0.0001));textureStore(dataTextureA,p,select(vec4f(rho,energy,vel),AEROGEL_MARK,all(gid.xy==vec2u(0u))));
 // Wisps: what the light crosses. The inside is combed into thick and thin; towards an edge, which is where the smoke
 // around is thinner on average than at its thickest, fewer and fewer threads are left.
 var seen=rho;var thread=1.0;
 if(rho>0.0005){
  let reach=i32(max(3.0,f32(du.y)/28.0));let half=reach/2;
  // eight loads round this pixel: how thick the smoke is there, and the flow without its per-pixel jitter
  var sum8=vec4f(0.0);var most=rho;
  for(var k=0;k<4;k=k+1){
   let turn=vec2i(select(0,select(1,-1,k==2),(k&1)==0),select(0,select(1,-1,k==3),(k&1)==1));
   let far=stateAt(p+turn*reach,d);let near=stateAt(p+vec2i(turn.x-turn.y,turn.x+turn.y)*half,d);
   sum8+=far+near;most=max(most,max(far.x,near.x));
  }
  let edge=max(clamp(1.15-sum8.x*0.125/most,0.0,1.0),0.7-0.7*smoothstep(0.02,0.16,rho)); // thin smoke is all edge
  let strand=wisps(uv*vec2f(aspect,1.0),(sum8.zw+vel+n.zw+s.zw+e.zw+w.zw)/13.0,u.config.x);
  thread=smoothstep(edge*1.35-0.3,edge*1.35+0.2,strand);seen=rho*thread*(0.45+1.1*strand);
 }
 let scene=textureSampleLevel(readTexture,u_sampler,clamp(uv+vel/vec2f(du)*5.0,vec2f(0.0),vec2f(1.0)),0.0).rgb;let grad=vec2f(e.x-w.x,n.x-s.x);let rim=pow(clamp(length(grad)*7.0,0.0,1.0),0.65);
 // ── Idea 1: Rayleigh lambda^-4 chromatic extinction (§12.2F). sigma = (650/lambda)^4 for R,G,B, normalised to mean 1 -> (0.41,0.80,1.79); the Blue Scatter slider
 // blends it toward grey (keeps its role: how blue the medium is). Transmitted light reddens, scattered light stays blue. In-scatter is also capped by the same
 // Beer-Lambert, (1-exp(-tau))/tau: the light the smoke scatters is what it removed from the beam, so thick smoke no longer scatters without limit (thin smoke unchanged).
 let sig=mix(vec3f(1.0),vec3f(0.41,0.80,1.79),clamp(scatter*0.4,0.0,1.0));let tau=seen*densityGain;let transC=exp(-tau*sig);let trans=(transC.x+transC.y+transC.z)/3.0;let selfAtt=(1.0-exp(-tau))/max(tau,0.001);
 // ── Idea 2: phase functions toward a lamp (§12.2F HG term + Rayleigh lobe). A lamp just behind the smoke drifts slowly; cosT is the angle between the view ray and the
 // lamp. Blue Rayleigh term gets 0.75(1+cos^2), warm Mie term gets a forward HG (g=0.6) with a soft inverse-square. Light Intensity keeps its role as the overall gain.
 let lampV=vec3f((vec2f(0.5+0.3*cos(u.config.x*0.17+0.6),0.3+0.1*sin(u.config.x*0.23))-uv)*vec2f(aspect,1.0),0.45);let lampD2=dot(lampV,lampV);let cosT=lampV.z*inverseSqrt(lampD2);
 let rPhase=0.75*(1.0+cosT*cosT);let mPhase=clamp(0.64/pow(1.36-1.2*cosT,1.5)*0.9/(0.25+lampD2),0.2,5.0);
 // ── Idea 3: energy-conserving bloom (§12.2F). HEAD's halo was added ON TOP of the core, doubling the light. Now the core gives up k of its scatter and the wide ring (inner
 // 4 taps + 4 diagonal taps at ~1/90 of the height) gets it back; k rides the HDR Bloom slider. Halo vector is HEAD's blue-white tint scaled to carry the same total at bloom 0.5.
 let br=i32(max(2.0,f32(du.y)/90.0));let wide=(n.y+s.y+e.y+w.y+stateAt(p+vec2i(br,br),d).y+stateAt(p+vec2i(-br,br),d).y+stateAt(p+vec2i(br,-br),d).y+stateAt(p+vec2i(-br,-br),d).y)*0.125;let k=0.4*bloom;
 let rayleigh=vec3f(0.18,0.62,2.4)*scatter;let mie=vec3f(2.6,1.45,0.42)*(0.35+0.65*audio.x);let hdr=(rayleigh*rPhase*(0.3+rim*thread)+mie*mPhase*energy)*seen*light*selfAtt*(1.0-k);
 // Cherenkov rings: one crossing every 4.3 s near the autopilot's plume, and one per click. Only the gel lights up.
 let gel=1.0-exp(-tau*4.0);var photons=0.0;
 if(gel>0.004){
  let crossing=floor(u.config.x/4.3);let since=u.config.x-crossing*4.3;let h=vec2f(hash21(vec2f(crossing%512.0,3.7)),hash21(vec2f(crossing%512.0,11.9)));
  let past=u.config.x-since-0.8;let plume=vec2f(0.5+0.28*sin(past*0.37),0.6+0.18*sin(past*0.53+1.3));
  photons=cherenkov((uv-plume)*vec2f(aspect,1.0)-(h-0.5)*0.12,since,h.x*40.0);
  for(var i=0u;i<clicks;i=i+1u){let event=u.ripples[i];photons=max(photons,cherenkov((uv-event.xy)*vec2f(aspect,1.0),u.config.x-event.z,fract(event.z)*40.0));}
 }
 let ring=vec3f(0.30,0.55,1.9)*photons*gel*(1.6+audio.z);
 let halo=corona(length(lampV.xy))*gel*transC*0.9;
 let color=scene*transC+hdr+(ring+halo)*light+wide*k*mix(1.0,0.25+0.75*thread,smoothstep(0.0,0.08,rho))*vec3f(0.75,1.63,3.75)+seen*audio*0.1;
 textureStore(writeTexture,p,vec4f(aces(color),clamp(1.0-trans+rim*0.2,0.0,1.0)));
 // Rescue (2027-01-01): depth was never written. The scene's own is passed on.
 textureStore(writeDepthTexture,p,vec4f(textureSampleLevel(readDepthTexture,non_filtering_sampler,uv,0.0).r,0.0,0.0,0.0));
}
