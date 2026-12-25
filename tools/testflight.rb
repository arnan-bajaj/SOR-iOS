# Lists the TestFlight builds, and expires every build of one version if you name it. Expiring can't be undone.
# Runs on GitHub, where the App Store Connect key is (.github/workflows/testflight.yml). Its log is public: no names in it.
#   ASC_KEY_ID=… KEY_FILE=key.p8 [EXPIRE=1.2.1] ruby tools/testflight.rb
require 'openssl'; require 'json'; require 'net/http'; require 'base64'

ID = ENV.fetch('ASC_KEY_ID').strip
ISSUER = ENV['ASC_ISSUER_ID'].to_s.strip.then { |s| s.empty? ? File.read(File.expand_path('../release.sh', __dir__), encoding: 'UTF-8')[/ASC_ISSUER_ID:-([0-9a-f-]{36})/, 1] : s }
KEY = OpenSSL::PKey.read(File.read(ENV.fetch('KEY_FILE')))

def stop(why)
  puts "::error::#{why}"
  exit 1
end

def call(path, patch = nil)
  enc = ->(s) { Base64.urlsafe_encode64(s, padding: false) }
  now = Time.now.to_i
  head = [{ alg: 'ES256', kid: ID, typ: 'JWT' }, { iss: ISSUER, iat: now - 30, exp: now + 600, aud: 'appstoreconnect-v1' }].map { |x| enc.(JSON.generate(x)) }.join('.')
  sig = OpenSSL::ASN1.decode(KEY.sign(OpenSSL::Digest.new('SHA256'), head)).value.map { |n| n.value.to_s(2).rjust(32, "\0") }.join
  uri = URI("https://api.appstoreconnect.apple.com#{path}")
  req = (patch ? Net::HTTP::Patch : Net::HTTP::Get).new(uri, 'Authorization' => "Bearer #{head}.#{enc.(sig)}", 'Content-Type' => 'application/json')
  req.body = JSON.generate(patch) if patch
  res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |h| h.request(req) }
  body = JSON.parse(res.body) rescue {}
  stop "Apple answered #{res.code}: #{body['errors'].to_a.map { |e| e['detail'] }.join(' ')}" unless res.code.start_with?('2')
  body
end

app = call('/v1/apps?filter%5BbundleId%5D=org.systemoverload.team')['data'].to_a.first or stop 'No such app.'
got = call("/v1/builds?filter%5Bapp%5D=#{app['id']}&filter%5Bexpired%5D=false&sort=-uploadedDate&limit=200&include=preReleaseVersion,buildBetaDetail")
extra = got['included'].to_a.to_h { |x| [[x['type'], x['id']], x['attributes']] }
rel = ->(b, name) { d = b.dig('relationships', name, 'data'); d ? extra[[d['type'], d['id']]] || {} : {} }
builds = got['data'].map { |b| { id: b['id'], build: b['attributes']['version'], state: b['attributes']['processingState'], version: rel.(b, 'preReleaseVersion')['version'], beta: rel.(b, 'buildBetaDetail') } }
puts 'Builds that haven\'t expired:'
builds.each { |b| puts "  #{b[:version]} (#{b[:build]}) #{b[:state]}, team #{b[:beta]['internalBuildState']}, outside testers #{b[:beta]['externalBuildState']}" }

want = ENV['EXPIRE'].to_s.strip
exit if want.empty?
old, rest = builds.partition { |b| b[:version] == want }
stop "There's no build of #{want} left to expire." if old.empty?
stop "#{want} is all there is, so nothing was expired." unless rest.any? { |b| b[:beta]['internalBuildState'] == 'IN_BETA_TESTING' }
old.each do |b|
  call("/v1/builds/#{b[:id]}", { data: { type: 'builds', id: b[:id], attributes: { expired: true } } })
  puts "Expired #{b[:version]} (#{b[:build]})"
end
