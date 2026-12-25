# Does the App Store Connect key work, before anyone waits for a build? Says what's wrong with it in words, never the key.
# Writes the key, tidied up, to the file named as the first argument (if there is one).
#   ASC_KEY_ID=… ASC_KEY=… ruby tools/ci/check-key.rb [out.p8]
require 'openssl'; require 'json'; require 'net/http'; require 'base64'

def stop(why)
  puts "::error::#{why}"
  exit 1
end
root = File.expand_path('../..', __dir__)
id = ENV['ASC_KEY_ID'].to_s.strip
issuer = ENV['ASC_ISSUER_ID'].to_s.strip
issuer = File.read("#{root}/release.sh", encoding: 'UTF-8')[/ASC_ISSUER_ID:-([0-9a-f-]{36})/, 1] if issuer.empty?
text = ENV['ASC_KEY'].to_s

stop 'ASC_KEY_ID and ASC_KEY have to be secrets of the testflight environment (README, TestFlight from GitHub).' if id.empty? || text.strip.empty?
stop "ASC_KEY_ID should be the key's 10 letters and digits. This one has #{id.length} characters." unless id =~ /\A[A-Z0-9]{10}\z/
# Pasting can lose the line breaks; the words around the key and the key itself are enough to put it back
body = text.gsub(/-----[^-]*-----/, '').gsub(/\\n|\s/, '')
stop 'ASC_KEY has no BEGIN line. Paste all the text in the .p8 file, from -----BEGIN PRIVATE KEY----- to -----END PRIVATE KEY-----.' unless text.include?('BEGIN PRIVATE KEY')
pem = "-----BEGIN PRIVATE KEY-----\n#{body.scan(/.{1,64}/).join("\n")}\n-----END PRIVATE KEY-----\n"
key = begin
  OpenSSL::PKey.read(pem)
rescue StandardError
  stop 'ASC_KEY is cut off or has something extra in it. Paste the whole .p8 file again.'
end
stop "ASC_KEY isn't an App Store Connect key." unless key.is_a?(OpenSSL::PKey::EC)

def ask(key, id, who, path)
  enc = ->(s) { Base64.urlsafe_encode64(s, padding: false) }
  now = Time.now.to_i
  head = [{ alg: 'ES256', kid: id, typ: 'JWT' }, { iat: now - 30, exp: now + 600, aud: 'appstoreconnect-v1' }.merge(who)].map { |x| enc.(JSON.generate(x)) }.join('.')
  rs = OpenSSL::ASN1.decode(key.sign(OpenSSL::Digest.new('SHA256'), head)).value.map { |n| n.value.to_s(2).rjust(32, "\0") }.join
  r = Net::HTTP.get_response(URI("https://api.appstoreconnect.apple.com#{path}"), { 'Authorization' => "Bearer #{head}.#{enc.(rs)}" })
  [r.code.to_i, (JSON.parse(r.body) rescue {})]
end
apps = '/v1/apps?filter%5BbundleId%5D=org.systemoverload.team&fields%5Bapps%5D=bundleId'
code, got = ask(key, id, { iss: issuer }, apps)
if code == 401
  stop 'This is an Individual Key. Signing needs a Team Key: App Store Connect > Users and Access > Integrations > Team Keys.' if ask(key, id, { sub: 'user' }, apps)[0] == 200
  stop "Apple doesn't accept this key. Either ASC_KEY_ID isn't the ID of this .p8 file, the key was revoked, or it was made in a different Apple team (the Issuer ID above the Team Keys list has to be #{issuer})."
end
stop "Apple says this key isn't allowed to see the app (#{code}). It needs the Admin role." if code == 403
stop "Apple answered #{code}. Try again in a few minutes." if code != 200
stop "The key works, but its Apple team doesn't have the app org.systemoverload.team." if got['data'].to_a.empty?
stop "The key works, but it doesn't have the Admin role, and Apple needs that to sign the app. Roles can't be changed later: make a new Team Key with Admin." if ask(key, id, { iss: issuer }, '/v1/users?limit=1')[0] == 403
File.write(ARGV[0], pem, perm: 0o600) if ARGV[0]
puts 'The App Store Connect key works.'
