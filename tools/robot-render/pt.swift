import Foundation
import Metal
import simd
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
// pt <out.png> <width> <height> <spp> <camera> [debug]
let A = CommandLine.arguments, W = Int(A[2])!, H = Int(A[3])!, SPP = Int(A[4])!
func load<T>(_ f: String, _ t: T.Type) -> [T] { let d = try! Data(contentsOf: URL(fileURLWithPath: f)); return d.withUnsafeBytes { Array($0.bindMemory(to: T.self)) } }
var V = load("mesh.v", SIMD3<Float>.self), I = load("mesh.t", UInt32.self), P = load("mesh.p", UInt32.self)
// ---- materials
struct Mat { var c: SIMD4<Float>; var p: SIMD4<Float> } // rgb + kind (0 solid, 1 glass) ; rough, metal, coat, glow
func lin(_ h: Int) -> SIMD3<Float> { func g(_ x: Int) -> Float { powf(Float(x)/255, 2.2) }; return SIMD3(g(h>>16&255), g(h>>8&255), g(h&255)) }
func m(_ h: Int, _ r: Float, _ me: Float, coat: Float = 0, glass: Bool = false) -> Mat { let c = lin(h); return Mat(c: SIMD4(c.x,c.y,c.z, glass ? 1 : 0), p: SIMD4(r, me, coat, 0)) }
// The real robot (photos, Jan 2027): red bumpers, black truss plates, carbon rollers, black wheels, red prints, bare aluminium
func kind(_ a: Mat, _ k: Float) -> Mat { var a = a; a.c.w = k; return a }
let alu = m(0xC4C9CF,0.34,1), satin = m(0xD3D6DA,0.26,1), steel = m(0xB9BDC3,0.22,1), dark = m(0x3A3D42,0.35,1)
let black = m(0x0E0F11,0.42,0,coat: 0.7), rubber = m(0x131416,0.62,0,coat: 0.25), red = m(0xBE0D18,0.48,0,coat: 0.35)
let carbon = kind(m(0x17191C,0.34,0.2,coat: 1),3), smoke = m(0xC3C8CC,0.42,0,coat: 0.6), fabric = kind(m(0xB40A17,0.85,0),2), plate = kind(m(0x0F1012,0.4,0.1,coat: 0.8),4)
var clear = m(0xEDF3F7,0.03,0,glass: true), frosted = m(0xE6ECF0,0.03,0,glass: true); clear.p.w = 0.012; frosted.p.w = 0.22
var mats = [Mat](); var counts = [String: Int]()
for l in try! String(contentsOfFile: "parts.tsv", encoding: .utf8).split(separator: "\n") {
  let f = l.split(separator: "\t").map { Float($0)! }; let tri = f[1], sx = f[4], sy = f[5], sz = f[6], cx = f[7], cy = f[8], cz = f[9]
  let s = [sx,sy,sz].sorted(); let (a,b,c) = (s[0],s[1],s[2]); let r: (Mat, String)
  let corner = abs(abs(cx)-276) < 75 && abs(abs(cy)-276) < 75 && cz < 190
  if (sy < 7 && sx > 550) { r = (plate,"REMOVED solid side") }
  else if (sy < 7 && sx > 400 && sz > 200 && abs(cy) > 300) { r = (clear,"clear side") }
  else if (sx < 3.5 && sy > 400 && sz > 200) { r = (clear,"clear sheet") }
  else if sx > 140 && sy > 600 && sx < 200 { r = (frosted,"frosted ramp") }
  else if c < 22 { r = (tri > 300 ? steel : dark,"fastener") }
  else if sx > 680 && sy > 680 { r = (dark,"belly") }
  else if (c > 400 && b < 51 && a > 20 && cz < 80) { r = (alu,"rail") }
  else if abs(sx-38) < 0.5 && sy > 400 { r = (carbon,"carbon roller") }
  else if abs(cx-578) < 4 && sx > 60 && sx < 110 { r = (rubber,"intake wheel") }
  else if abs(cx-521) < 4 && sx > 50 && sx < 110 { r = (smoke,"intake wheel 2") }
  else if c > 250 && b < 15 { r = (cz < 30 ? satin : dark,"shaft") }
  else if corner && sx > 90 && sz > 85 && cz < 60 { r = (rubber,"tread") }
  else if corner && c > 100 { r = (satin,"module plate") }
  else if corner { r = (abs(sx-sy) < 1 && sz < 40 ? steel : black,"module") }
  else if cx < -130 && cx > -150 && sx > 20 && sx < 24 && sy > 110 { r = (red,"red pulley") }
  else if cx < -100 && cz > 300 && abs(sy-sz) < 4 && sy > 60 && sx < 120 && sx > 20 { r = (rubber,"flywheel") }
  else if cx < -100 && sx < 7 && sy > 90 && sz > 90 { r = (satin,"shooter plate") }
  else if sy < 7 && sx > 200 && sz > 100 { r = (satin,"inner plate") }
  else if cx < -200 && sx > 150 && sy > 200 { r = (red,"red print") }
  else if abs(sx-25.4) < 0.5 && abs(sz-181) < 2 { r = (red,"hood rail") }
  else if (abs(sx-sz) < 1.5 || abs(sx-sy) < 1.5 || abs(sy-sz) < 1.5) && a < 26 && b > 22 && tri > 1200 { r = (steel,"gear") }
  else if (abs(sx-sz) < 3 || abs(sx-sy) < 3 || abs(sy-sz) < 3) && b > 52 && b < 70 && c < 140 { r = (black,"motor") }
  else if sx > 100 && sy > 100 && sz > 30 && cz < 80 { r = (black,"box") }
  else { r = (alu,"other") }
  mats.append(r.0); counts[r.1, default: 0] += 1 }
print(counts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
// ---- what the CAD leaves out
do { var i2 = [UInt32](), p2 = [UInt32](); let plates = Set(mats.indices.filter { mats[$0].c.w == 4 }.map { UInt32($0) })
  i2.reserveCapacity(I.count); for i in 0..<P.count where !plates.contains(P[i]) { i2 += I[(i*3)..<(i*3+3)]; p2.append(P[i]) }; I = i2; P = p2 }
func add(_ m: Mat, _ v: [SIMD3<Float>], _ t: [Int]) { let b = V.count, k = UInt32(mats.count); V += v; mats.append(m); I += t.map { UInt32($0+b) }; P += [UInt32](repeating: k, count: t.count/3) }
// the side plates: two faces each; the truss is cut in the shader
for s: Float in [-1, 1] { var v = [SIMD3<Float>](); for y: Float in [342.9, 349.3] { v += [[-220,s*y,40],[345,s*y,40],[345,s*y,565],[-220,s*y,565]] }; add(plate, v, [0,1,2,0,2,3,4,5,6,4,6,7]) }
func rod(_ m: Mat, x: Float, z: Float, r: Float, y0: Float, y1: Float) { let k = 24; var v = [SIMD3<Float>](), t = [Int](); for y in [y0,y1] { for i in 0..<k { let a = Float(i)/Float(k)*2 * .pi; v.append([x+r*cos(a), y, z+r*sin(a)]) } }
  for i in 0..<k { let j = (i+1)%k; t += [i,j,k+j,i,k+j,k+i] }; for i in 1..<k-1 { t += [0,i,i+1,k,k+i,k+i+1] }; add(m, v, t) }
rod(black, x: 205, z: 498, r: 6.5, y0: -343, y1: 343); for y: Float in [-318, 0, 318] { rod(black, x: 205, z: 498, r: 11, y0: y-16, y1: y+16) }
do { // bumpers: one padded, rounded profile swept round the frame
  var prof = [(Float, Float)](); let lo: Float = 38, hi: Float = 164, T: Float = 84
  for (cx, cz, r, a0) in [(Float(12), hi-12, Float(12), Float.pi), (T-19, hi-19, 19, .pi/2), (T-19, lo+19, 19, 0), (12, lo+12, 12, -.pi/2)] { for i in 0...9 { let a = a0 - Float(i)/9 * .pi/2; prof.append((cx+r*cos(a), cz+r*sin(a))) } }
  var v = [SIMD3<Float>](), t = [Int](); let m = prof.count; var ring = 0
  for q in 0..<4 { let base = Float(q) * .pi/2; for i in 0...8 { let a = base + Float(i)/8 * .pi/2; ring += 1
    for (o, z) in prof { let h = 351+o, r = 3+14*o/T; let sx: Float = (q == 0 || q == 3) ? 1 : -1, sy: Float = q < 2 ? 1 : -1; v.append([sx*(h-r)+r*cos(a), sy*(h-r)+r*sin(a), z]) } } }
  for i in 0..<ring { let j = (i+1)%ring; for k in 0..<m { let l = (k+1)%m; t += [i*m+k, j*m+k, j*m+l, i*m+k, j*m+l, i*m+l] } }
  add(fabric, v, t) }
let n = P.count
// 6059 in block numerals
let NW = 1024, NH = 320; var num = [UInt8](repeating: 0, count: NW*NH)
do { let c = CGContext(data: &num, width: NW, height: NH, bitsPerComponent: 8, bytesPerRow: NW, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
  let six: [(CGFloat,CGFloat)] = [(51,71),(51,79),(39,91),(21,91),(9,79),(9,21),(21,9),(39,9),(51,21),(51,44),(39,56),(9,56)], nine = six.map { (60-$0.0, 100-$0.1) }
  let five: [(CGFloat,CGFloat)] = [(56,91),(9,91),(9,55),(39,55),(51,43),(51,21),(39,9),(21,9),(9,21),(9,29)], zero: [(CGFloat,CGFloat)] = [(9,21),(21,9),(39,9),(51,21),(51,79),(39,91),(21,91),(9,79)]
  c.scaleBy(x: 3, y: 3); c.setLineJoin(.miter); c.setLineCap(.butt)
  for pass in 0..<2 { c.setStrokeColor(gray: pass == 0 ? 0.5 : 1, alpha: 1); c.setLineWidth(pass == 0 ? 20 : 15); for (i,g) in [six,zero,five,nine].enumerated() { c.beginPath(); c.addLines(between: g.map { CGPoint(x: 34+CGFloat(i)*73+$0.0, y: 3+$0.1) }); if i == 1 { c.closePath() }; c.strokePath() } } }
// ---- metres, y up, floor at 0 ; smooth normals within 35 degrees
var lo = SIMD3<Float>(repeating: 1e9); for v in V { lo = simd_min(lo, v) }
print("floor", lo.z); let pos = V.map { SIMD3<Float>($0.x, $0.z - lo.z, -$0.y) * 0.001 }
var fn = [SIMD3<Float>](repeating: .zero, count: n); for i in 0..<n { let a = pos[Int(I[i*3])], b = pos[Int(I[i*3+1])], c = pos[Int(I[i*3+2])]; fn[i] = simd_cross(b-a, c-a) }
var start = [Int32](repeating: 0, count: V.count+1); for i in I { start[Int(i)+1] += 1 }; for i in 0..<V.count { start[i+1] += start[i] }
var fill = start, adj = [Int32](repeating: 0, count: n*3); for i in 0..<n*3 { let v = Int(I[i]); adj[Int(fill[v])] = Int32(i/3); fill[v] += 1 }
var nor = [SIMD3<Float>](repeating: .zero, count: n*3)
nor.withUnsafeMutableBufferPointer { o in nonisolated(unsafe) let o = o
  DispatchQueue.concurrentPerform(iterations: 64) { k in for i in (n*k/64)..<(n*(k+1)/64) { let g = simd_normalize(fn[i]); for c in 0..<3 { let v = Int(I[i*3+c]); var s = SIMD3<Float>.zero
    for q in start[v]..<start[v+1] { let j = Int(adj[Int(q)]); if P[j] == P[i] { let l = simd_length(fn[j]); if l > 0 && simd_dot(fn[j]/l, g) > 0.82 { s += fn[j] } } }
    let l = simd_length(s); o[i*3+c] = l > 0 ? s/l : g } } } }
let src = """
#include <metal_stdlib>
#include <metal_raytracing>
using namespace metal; using namespace raytracing;
struct Mat { float4 c, p; };
struct U { float4 eye, x, y, z; uint w, h, frame, seed; float aperture, focus, exposure, pad; };
struct R { uint s; float n() { s = s*747796405u+2891336453u; uint w = ((s>>((s>>28u)+4u))^s)*277803737u; return float((w>>22u)^w)*2.3283064e-10; } };
float3x3 basis(float3 n) { float s = n.z >= 0 ? 1. : -1.; float a = -1/(s+n.z), b = n.x*n.y*a; return float3x3(float3(1+s*n.x*n.x*a, s*b, -s*n.x), float3(b, s+n.y*n.y*a, -n.y), n); }
float box(float3 d, float3 c, float3 u, float3 v, float su, float sv, float soft) { float k = dot(d,c); if (k <= 0) return 0; float3 q = d/k; return smoothstep(su+soft, su-soft, abs(dot(q,u)))*smoothstep(sv+soft, sv-soft, abs(dot(q,v))); }
// The studio: one big soft key above, a warm strip on one side, blue and violet on the other, a cool rim behind. The app's colours.
float3 sky(float3 d) {
  float3 c = mix(float3(.035,.037,.042), float3(.15,.16,.18), smoothstep(-.3,1.,d.y));
  c += float3(1.0,.98,.96)*4.9*box(d, normalize(float3(.25,1,.25)), normalize(float3(1,-.25,0)), normalize(float3(0,-.25,1)), .62,.5,.16);
  c += float3(1.0,.95,.89)*6.0*box(d, normalize(float3(.9,.35,-.8)), normalize(float3(.8,0,.9)), float3(0,1,0), .34,.62,.12);
  c += float3(.90,.95,1.0)*6.5*box(d, normalize(float3(-1,.45,.55)), normalize(float3(.55,0,1)), float3(0,1,0), .42,.55,.12);
  c += float3(1.0,.24,.20)*2.6*box(d, normalize(float3(-.5,.22,-1)), normalize(float3(1,0,-.5)), float3(0,1,0), .42,.40,.12);
  c += float3(.97,.98,1.0)*2.4*box(d, normalize(float3(.55,.35,1)), normalize(float3(1,0,-.55)), float3(0,1,0), .50,.30,.14);
  return c; }
float cap(float2 p, float2 a, float2 b) { float2 q = p-a, e = b-a; return length(q-e*clamp(dot(q,e)/dot(e,e),0.,1.)); }
float poly(float2 p, constant float2* v, int n) { float d = dot(p-v[0],p-v[0]), s = 1; for (int i = 0, j = n-1; i < n; j = i, i++) { float2 e = v[j]-v[i], w = p-v[i], b = w-e*clamp(dot(w,e)/dot(e,e),0.,1.); d = min(d,dot(b,b)); bool3 c = bool3(p.y>=v[i].y, p.y<v[j].y, e.x*w.y>e.y*w.x); if (all(c)||all(!c)) s = -s; } return s*sqrt(d); }
float smin(float a, float b, float k) { float h = max(k-abs(a-b),0.)/k; return min(a,b)-h*h*k*.25; }
constant float2 OUT[6] = {{-203,57},{-203,455},{-140,543},{170,522},{212,480},{318,57}};
constant float2 GAP[5] = {{-16,30},{-16,62},{14,88},{206,218},{238,30}};
constant float2 BAR[30] = {{-140,392},{240,372},{-140,232},{262,262}, {-140,392},{-88,545},{-88,545},{-28,388},{-28,388},{42,535},{42,535},{104,380},{104,380},{160,528}, {-140,392},{-84,234},{-84,234},{-28,388},{-28,388},{38,240},{38,240},{104,380},{104,380},{172,250},{172,250},{238,372}, {-140,232},{-84,60},{-84,60},{-30,236}};
// The side plate in millimetres: negative is metal
float truss(float2 p) { float o = poly(p,OUT,6)-12; o = max(o, -poly(p,GAP,5)); o = max(o, 36-length(p-float2(234,203)));
  float m = -(o+15); for (int i = 0; i < 15; i++) m = smin(m, cap(p,BAR[i*2],BAR[i*2+1])-6.5, 9);
  m = min(m, p.x+150); // the back edge carries the electronics, so it's nearly solid
  float h = min(length(p-float2(-176,420))-15, min(length(p-float2(-176,330))-19, min(length(p-float2(-176,235))-15, length(p-float2(-176,140))-19)));
  return max(max(o,m), -h); }
float2 trussN(float2 p) { float e = .4; return normalize(float2(truss(p+float2(e,0))-truss(p-float2(e,0)), truss(p+float2(0,e))-truss(p-float2(0,e)))+1e-6); }
float hash(float2 p) { p = fract(p*float2(123.34,456.21)); p += dot(p,p+45.32); return fract(p.x*p.y); }
float vn(float2 p) { float2 i = floor(p), f = fract(p); f = f*f*(3-2*f); return mix(mix(hash(i),hash(i+float2(1,0)),f.x), mix(hash(i+float2(0,1)),hash(i+1),f.x), f.y); }
float cloth(float2 p) { return vn(p*float2(7,30)+vn(p*5)*2)*.0085 + vn(p*float2(34,70)+7)*.0016; }
float3 ggx(float3 v, float3 n, float a, thread R& r) { float x = r.n(), p = 6.2831853*r.n(); float ct = sqrt((1-x)/(1+(a*a-1)*x)), st = sqrt(max(0.,1-ct*ct)); return basis(n)*float3(st*cos(p), st*sin(p), ct); }
kernel void trace(texture2d<float, access::read_write> out [[texture(0)]], constant U& u [[buffer(0)]], device const float3* pos [[buffer(1)]], device const uint* idx [[buffer(2)]], device const packed_float3* nor [[buffer(3)]], device const uint* pid [[buffer(4)]], device const Mat* mats [[buffer(5)]], device const uchar* num [[buffer(7)]], primitive_acceleration_structure as [[buffer(6)]], uint2 g [[thread_position_in_grid]]) {
  R r; r.s = (g.x*1973u+g.y*9277u+u.frame*26699u+u.seed)|1u; r.n(); r.s ^= g.y*7919u; r.n();
  float2 px = (float2(g)+float2(r.n(),r.n()))/float2(u.w,u.h)*2-1; px.y = -px.y;
  float3 d = normalize(u.z.xyz + px.x*u.x.xyz*(float(u.w)/u.h) + px.y*u.y.xyz), o = u.eye.xyz;
  { float a = 6.2831853*r.n(), q = sqrt(r.n())*u.aperture; float3 f = o+d*u.focus; o += normalize(u.x.xyz)*cos(a)*q + normalize(u.y.xyz)*sin(a)*q; d = normalize(f-o); }
  float3 T = 1, L = 0; float alpha = 1; bool straight = true, floorHit = false; float fl = 1;
  intersector<triangle_data> is; is.assume_geometry_type(geometry_type::triangle); is.force_opacity(forced_opacity::opaque);
  for (int b = 0; b < 22; b++) {
    ray ry(o, d, 1e-5, 50); auto h = is.intersect(ry, as);
    float tf = (straight && d.y < 0) ? -o.y/d.y : 1e9;
    if (straight && tf > 0 && (h.type == intersection_type::none || h.distance > tf)) {
      // The floor only exists as what the robot does to it: a soft shadow and a faint reflection, both fading outwards
      float3 q = o+d*tf; fl = smoothstep(1.15, .45, length((q.xz-float2(.13,0))/float2(1.15,1.0)));
      float3 rd = reflect(d, normalize(float3((r.n()-.5)*.05,1,(r.n()-.5)*.05))); 
      float a2 = 6.2831853*r.n(), r2 = r.n(); float3 sd = float3(sqrt(r2)*cos(a2), sqrt(1-r2), sqrt(r2)*sin(a2));
      ray sr(q+float3(0,1e-4,0), sd, 1e-4, 1.2); auto sh = is.intersect(sr, as); float oc = sh.type == intersection_type::none ? 0 : .8;
      ray rr(q+float3(0,1e-4,0), rd, 1e-4, .6); auto rh = is.intersect(rr, as);
      if (rh.type == intersection_type::none) { alpha = oc*fl; break; }
      floorHit = true; alpha = (oc*.75+.25)*fl; T *= .26*fl*(1-rh.distance/.6); straight = false; o = q+float3(0,1e-4,0); d = rd; continue; }
    if (h.type == intersection_type::none) { if (straight) alpha = 0; else L += T*min(sky(d), 12.); break; }
    uint k = h.primitive_id; float2 bc = h.triangle_barycentric_coord; Mat m = mats[pid[k]];
    float3 a = pos[idx[k*3]], e1 = pos[idx[k*3+1]]-a, e2 = pos[idx[k*3+2]]-a; float3 gn = normalize(cross(e1,e2));
    float3 nn = normalize(float3(nor[k*3])*(1-bc.x-bc.y)+float3(nor[k*3+1])*bc.x+float3(nor[k*3+2])*bc.y);
    float3 p = o+d*h.distance; if (dot(gn,d) > 0) gn = -gn; if (dot(nn,gn) < 0) nn = -nn; if (dot(nn,-d) < .02) nn = gn;
    float3 col0 = m.c.rgb; float ro = m.p.x;
    if (m.c.w > 3.5) { // the truss plate
      float2 q = float2(p.x, p.y)*1000+float2(0,u.pad); float s = truss(q); float oz = p.z > 0 ? 1. : -1.; bool entering = (abs(p.z) > .346) == (d.z*oz < 0);
      if (s > 0) { bool wall = false; if (entering) { float l = length(d.xy), t = 0, tx = .0064/max(abs(d.z),1e-4);
          for (int i = 0; i < 40 && t < tx; i++) { float e = truss(q+d.xy*t*1000); if (e < .03) { wall = true; break; } t += max(e,.05)*.001/max(l,1e-3); }
          if (wall) { ray wr(p+d*1e-5, d, 1e-5, t); auto wh = is.intersect(wr, as); if (wh.type != intersection_type::none) wall = false; else { p += d*t; float2 g2 = trussN(float2(p.x,p.y)*1000+float2(0,u.pad)); gn = nn = float3(g2,0); if (dot(gn,d) > 0) gn = nn = -d; } } }
        if (!wall) { o = p+d*2e-5; continue; } }
      else if (s > -1.3) { float2 g2 = trussN(q); nn = normalize(gn+float3(g2,0)*.8*(1+s/1.3)); } }
    else if (m.c.w > 2.5) { // carbon tube: a 2x2 twill under gloss
      float2 w = float2(p.z, (p.x+p.y)*.9)/.0032; float2 c2 = floor(w); bool tw = fmod(abs(c2.x+c2.y),4.) < 2; col0 *= tw ? 2.1 : .55; ro = tw ? .28 : .42; }
    else if (m.c.w > 1.5) { // bumper cloth, with the numbers sewn on
      float3 ax = abs(gn); float2 q = ax.y > .7 ? p.xz : ax.x > ax.z ? p.zy : p.xy; float e = .002; float h0 = cloth(q); float2 dh = float2(cloth(q+float2(e,0))-h0, cloth(q+float2(0,e))-h0)/e;
      nn = ax.y > .7 ? normalize(nn-float3(dh.x,0,dh.y)) : ax.x > ax.z ? normalize(nn-float3(0,dh.y,dh.x)) : normalize(nn-float3(dh.x,dh.y,0));
      col0 *= .86+.28*hash(floor(q/.0011));
      if (ax.y < .5) { float3 rt = ax.x > ax.z ? float3(0,0,-sign(gn.x)) : float3(sign(gn.z),0,0); float2 uv = float2(dot(p,rt)/.340+.5, (p.y*1000+u.pad-101)/106.25+.5);
        if (all(uv > 0) && all(uv < 1)) { int2 i = int2(uv.x*1023, (1-uv.y)*319); float a = num[i.y*1024+i.x]/255.; if (a > .75) { col0 = float3(.86,.86,.85); ro = .7; } else if (a > .25) col0 = float3(.30,.30,.31); } } }
    if (m.c.w > .5 && m.c.w < 1.5) { // a polycarbonate sheet: clear and tinted face on, glowing along its cut edges
      ray in(p-gn*2e-5, -gn, 1e-5, .012); auto ih = is.intersect(in, as); ray bk(p+gn*2e-5, gn, 1e-5, .012); auto bh = is.intersect(bk, as); bool edge = ih.type == intersection_type::none && bh.type == intersection_type::none;
      if (edge) { L += T*float3(.9,.96,1)*.34; T *= .55; straight = false; d = normalize(basis(gn)*float3(r.n()-.5, r.n()-.5, .6)); o = p+gn*2e-5; continue; }
      float F = .04+.96*pow(1-abs(dot(gn,d)),5.); F = min(F*.24, .5); // as through a polarizing filter: what's behind the sheet matters more than its glare
      if (r.n() < F) { d = reflect(d,gn); o = p+gn*2e-5; if (straight) { straight = false; } }
      else { if (straight && r.n() < m.p.w) { L += T*m.c.rgb*mix(.16,.34,gn.y*.5+.5); break; } T *= mix(float3(1), m.c.rgb, .4); o = p-gn*2e-5; }
      continue; }
    straight = false;
    float rough = ro, metal = m.p.y; float3 col = col0; float3 v = -d; float c5 = pow(1-max(dot(nn,v),0.),5.);
    float coat = m.p.z*(.04+.96*c5);
    if (r.n() < coat) { float3 hv = ggx(v,nn,.01,r); d = reflect(d,hv); }
    else { float3 F0 = mix(float3(.04),col,metal); float3 F = F0+(1-F0)*c5*(1-rough*.6); float ps = clamp(max3(F.x,F.y,F.z), .05, .98);
      if (r.n() < ps) { float al = rough*rough; float3 hv = ggx(v,nn,al,r); float3 nd = reflect(d,hv); if (dot(nd,gn) <= 0) break; T *= F/ps; d = nd; }
      else { float q = 6.2831853*r.n(), r2 = r.n(); d = basis(nn)*float3(sqrt(r2)*cos(q), sqrt(r2)*sin(q), sqrt(1-r2)); if (dot(d,gn) <= 0) break; T *= col*(1-metal)*(1-F)/(1-ps); } }
    o = p+gn*2e-5;
    if (b > 3) { float q = min(max3(T.x,T.y,T.z), .95); if (r.n() > q) break; T /= q; } }
  if (any(isnan(L)) || any(isinf(L))) L = 0; L = min(L, 14.);
  float4 cur = float4(L*(alpha > 0 || floorHit ? 1. : 0.), alpha), old = u.frame == 0 ? float4(0) : out.read(g); out.write(old+cur, g); }
"""
let dev = MTLCreateSystemDefaultDevice()!, q = dev.makeCommandQueue()!
let lib = try! dev.makeLibrary(source: src, options: nil), pipe = try! dev.makeComputePipelineState(function: lib.makeFunction(name: "trace")!)
func buf<T>(_ a: [T]) -> MTLBuffer { a.withUnsafeBytes { dev.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)! } }
let bp = buf(pos), bi = buf(I), bn = buf(nor.flatMap { [$0.x,$0.y,$0.z] }), bq = buf(P), bm = buf(mats), bnum = buf(num)
let gd = MTLAccelerationStructureTriangleGeometryDescriptor(); gd.vertexBuffer = bp; gd.vertexStride = 16; gd.indexBuffer = bi; gd.indexType = .uint32; gd.triangleCount = n
let ad = MTLPrimitiveAccelerationStructureDescriptor(); ad.geometryDescriptors = [gd]
let sz = dev.accelerationStructureSizes(descriptor: ad), acc = dev.makeAccelerationStructure(size: sz.accelerationStructureSize)!, scr = dev.makeBuffer(length: sz.buildScratchBufferSize, options: .storageModePrivate)!
do { let c = q.makeCommandBuffer()!, e = c.makeAccelerationStructureCommandEncoder()!; e.build(accelerationStructure: acc, descriptor: ad, scratchBuffer: scr, scratchBufferOffset: 0); e.endEncoding(); c.commit(); c.waitUntilCompleted() }
let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba32Float, width: W, height: H, mipmapped: false); td.usage = [.shaderRead,.shaderWrite]; td.storageMode = .shared; let tex = dev.makeTexture(descriptor: td)!
struct U { var eye, x, y, z: SIMD4<Float>; var w, h, frame, seed: UInt32; var ap, focus, ex, pad: Float }
let cams: [String: (SIMD3<Float>, SIMD3<Float>, Float)] = ["front": ([2.05,1.25,1.75],[0.13,0.25,0.0],26), "low": ([2.2,0.62,1.7],[0.13,0.26,0.0],26), "back": ([-1.9,1.2,1.75],[0.1,0.26,0],26), "real": ([1.66,1.2,1.94],[0.085,0.215,0.0],26.5), "hero": ([1.72,1.55,1.72],[0.13,0.23,0.0],27), "hero2": ([-1.55,1.35,1.9],[0.1,0.24,0],27), "high": ([1.7,1.9,1.6],[0.13,0.22,0],26)]
let (eye, at, fov) = cams[A[5]]!; let z = simd_normalize(at-eye), x = simd_normalize(simd_cross(z,[0,1,0])), y = simd_cross(x,z), tf = tanf(fov/2 * .pi/180)
func s4(_ v: SIMD3<Float>) -> SIMD4<Float> { SIMD4(v.x,v.y,v.z,0) }
let t0 = Date()
for f in 0..<SPP { var u = U(eye: s4(eye), x: s4(x*tf), y: s4(y*tf), z: s4(z), w: UInt32(W), h: UInt32(H), frame: UInt32(f), seed: 7, ap: 0.006, focus: simd_length(at-eye)-0.25, ex: 1, pad: lo.z)
  let c = q.makeCommandBuffer()!, e = c.makeComputeCommandEncoder()!; e.setComputePipelineState(pipe); e.setTexture(tex, index: 0); e.setBytes(&u, length: MemoryLayout<U>.stride, index: 0)
  for (i,b) in [bp,bi,bn,bq,bm].enumerated() { e.setBuffer(b, offset: 0, index: i+1) }; e.setAccelerationStructure(acc, bufferIndex: 6); e.setBuffer(bnum, offset: 0, index: 7); e.useResource(acc, usage: .read)
  e.dispatchThreads(MTLSize(width: W, height: H, depth: 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)); e.endEncoding(); c.commit(); if f % 8 == 7 || f == SPP-1 { c.waitUntilCompleted(); if let e = c.error { print(e); exit(1) } } }
print("render", Date().timeIntervalSince(t0), "s")
var px = [SIMD4<Float>](repeating: .zero, count: W*H); tex.getBytes(&px, bytesPerRow: W*16, from: MTLRegionMake2D(0,0,W,H), mipmapLevel: 0)
func tone(_ c: SIMD3<Float>) -> SIMD3<Float> { // filmic, but keeps colours saturated
  let c = c*0.9; func f(_ x: Float) -> Float { max(0,min(1,(x*(2.51*x+0.03))/(x*(2.43*x+0.59)+0.14))) }
  let l = simd_dot(c,[0.2126,0.7152,0.0722]); let k = l > 1e-5 ? f(l)/l : 0; let a = c*k, b = SIMD3(f(c.x),f(c.y),f(c.z)); return simd_clamp(a*0.2+b*0.8, .zero, .one) }
var out = [UInt8](repeating: 0, count: W*H*4)
for i in 0..<W*H { let s = px[i]/Float(SPP), a = min(max(s.w,0),1); var c = a > 0.002 ? SIMD3(s.x,s.y,s.z)/a : .zero; c = tone(c); for k in 0..<3 { let e = c[k] <= 0.0031308 ? c[k]*12.92 : 1.055*powf(c[k],1/2.4)-0.055; out[i*4+k] = UInt8(e*a*255+0.5) }; out[i*4+3] = UInt8(a*255+0.5) }
let cx = CGContext(data: &out, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W*4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let ds = CGImageDestinationCreateWithURL(URL(fileURLWithPath: A[1]) as CFURL, UTType.png.identifier as CFString, 1, nil)!; CGImageDestinationAddImage(ds, cx.makeImage()!, nil); CGImageDestinationFinalize(ds)
