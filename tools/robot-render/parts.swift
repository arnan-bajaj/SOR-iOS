import Foundation
// STL -> welded mesh split into connected parts. Writes verts/tris/part ids, prints parts by size.
let d = try! Data(contentsOf: URL(fileURLWithPath: "robot.stl"), options: .mappedIfSafe)
let n = d.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: 80, as: UInt32.self)) }
struct K: Hashable { let x: Int32, y: Int32, z: Int32 }
var map = [K: UInt32](minimumCapacity: n/2); var v = [SIMD3<Float>](); var t = [UInt32](); t.reserveCapacity(n*3)
d.withUnsafeBytes { p in for i in 0..<n { let o = 84+i*50+12
  for c in 0..<3 { let q = o+c*12
    let a = SIMD3<Float>(p.loadUnaligned(fromByteOffset: q, as: Float.self), p.loadUnaligned(fromByteOffset: q+4, as: Float.self), p.loadUnaligned(fromByteOffset: q+8, as: Float.self))
    let k = K(x: Int32((a.x*200).rounded()), y: Int32((a.y*200).rounded()), z: Int32((a.z*200).rounded()))
    if let e = map[k] { t.append(e) } else { let e = UInt32(v.count); map[k] = e; v.append(a); t.append(e) } } } }
var par = [UInt32](0..<UInt32(n))
func f(_ a: UInt32) -> UInt32 { var a = a; while par[Int(a)] != a { par[Int(a)] = par[Int(par[Int(a)])]; a = par[Int(a)] }; return a }
// join triangles over edges that exactly two triangles share, so parts that only touch stay apart
var ed = [(UInt64, UInt32)](); ed.reserveCapacity(n*3)
for i in 0..<n { for c in 0..<3 { let a = t[i*3+c], b = t[i*3+(c+1)%3]; if a != b { ed.append((UInt64(min(a,b))<<32 | UInt64(max(a,b)), UInt32(i))) } } }
ed.sort { $0.0 < $1.0 }
var e = 0; while e < ed.count { var g = e; while g < ed.count && ed[g].0 == ed[e].0 { g += 1 }
  if g-e == 2 { let a = f(ed[e].1), b = f(ed[e+1].1); if a != b { par[Int(b)] = a } }; e = g }
struct P { var lo = SIMD3<Float>(repeating: 1e9), hi = SIMD3<Float>(repeating: -1e9), n = 0, area: Float = 0, vol: Float = 0 }
var id = [UInt32: Int](); var ps = [P](); var pid = [UInt32](repeating: 0, count: n)
func cr(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { SIMD3(a.y*b.z-a.z*b.y, a.z*b.x-a.x*b.z, a.x*b.y-a.y*b.x) }
for i in 0..<n { let r = f(UInt32(i)); let k = id[r] ?? { id[r] = ps.count; ps.append(P()); return ps.count-1 }(); pid[i] = UInt32(k)
  let a = v[Int(t[i*3])], b = v[Int(t[i*3+1])], c = v[Int(t[i*3+2])]; let m = cr(b-a, c-a)
  for q in [a,b,c] { ps[k].lo = pointwiseMin(ps[k].lo, q); ps[k].hi = pointwiseMax(ps[k].hi, q) }
  ps[k].n += 1; ps[k].area += (m*m).sum().squareRoot()/2; ps[k].vol += (a*cr(b,c)).sum()/6 }
v.withUnsafeBytes { try! Data($0).write(to: URL(fileURLWithPath: "mesh.v")) }; t.withUnsafeBytes { try! Data($0).write(to: URL(fileURLWithPath: "mesh.t")) }; pid.withUnsafeBytes { try! Data($0).write(to: URL(fileURLWithPath: "mesh.p")) }
var out = ""; for (i,p) in ps.enumerated() { let s = p.hi-p.lo, c = (p.hi+p.lo)/2; out += String(format: "%d\t%d\t%.0f\t%.0f\t%.1f\t%.1f\t%.1f\t%.0f\t%.0f\t%.0f\n", i,p.n,p.area,p.vol,s.x,s.y,s.z,c.x,c.y,c.z) }
try! out.write(toFile: "parts.tsv", atomically: true, encoding: .utf8); print("verts",v.count,"tris",n,"parts",ps.count)
