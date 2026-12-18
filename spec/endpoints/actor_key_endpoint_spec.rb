require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "openssl"
require "uri" unless defined?(URI)

describe ChefZero::Endpoints::ActorKeyEndpoint do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", "name" => "org", "full_name" => "Org")
    expect(code).to eq "201"
  end
  after :all do
    @server.stop
  end

  def self.actor_root(actors)
    actors == "clients" ? "/organizations/org/clients" : "/users"
  end

  def request(method, path, body = nil)
    uri = URI(@server.url)
    req = Net::HTTP.const_get(method.capitalize).new(path,
      "Accept" => "application/json",
      "Content-Type" => "application/json",
      "X-Ops-Server-API-Version" => "1")
    req.body = JSON.generate(body) if body
    response = Net::HTTP.new(uri.host, uri.port).request(req)
    [response.code, response.body.to_s.empty? ? nil : JSON.parse(response.body), response]
  end

  %w{clients users}.each do |actors|
    context "PUT /#{actors}/NAME/keys/KEY" do
      let(:name) { "#{actors}-#{rand(1 << 32).to_s(16)}" }
      let(:root) { self.class.actor_root(actors) }
      let(:keys) { "#{root}/#{name}/keys" }
      let(:path) { "#{keys}/k1" }
      let(:public_key) { OpenSSL::PKey::RSA.new(2048).public_key.to_pem }

      before :each do
        body = { "name" => name, "create_key" => true }
        body.merge!("username" => name, "display_name" => name, "email" => "#{name}@example.com", "password" => "secret") if actors == "users"
        code, = request(:post, root, body)
        expect(code).to eq "201"
        code, = request(:post, keys, "name" => "k1", "public_key" => public_key, "expiration_date" => "infinity")
        expect(code).to eq "201"
      end

      it "updates only the fields it is given" do
        code, body = request(:put, path, "expiration_date" => "2040-01-01T00:00:00Z")
        expect(code).to eq "200"
        expect(body).to eq("expiration_date" => "2040-01-01T00:00:00Z")

        _, key = request(:get, path)
        expect(key).to eq("name" => "k1", "public_key" => public_key, "expiration_date" => "2040-01-01T00:00:00Z")
      end

      it "stores a public key it is given" do
        new_key = OpenSSL::PKey::RSA.new(2048).public_key.to_pem
        code, body = request(:put, path, "public_key" => new_key)
        expect(code).to eq "200"
        expect(body).to eq("public_key" => new_key)
        expect(request(:get, path)[1]).to eq("name" => "k1", "public_key" => new_key, "expiration_date" => "infinity")
      end

      it "generates a new key pair when create_key is true" do
        code, body = request(:put, path, "create_key" => true)
        expect(code).to eq "200"
        expect(body).not_to have_key("create_key")
        expect(body["private_key"]).to start_with("-----BEGIN RSA PRIVATE KEY-----")
        expect(body["public_key"]).not_to eq public_key

        stored = request(:get, path)[1]
        expect(stored["public_key"]).to eq body["public_key"]
        expect(stored["name"]).to eq "k1"
        expect(OpenSSL::PKey::RSA.new(body["private_key"]).public_key.to_pem).to eq stored["public_key"]
      end

      it "drops create_key from the response when it is false" do
        code, body = request(:put, path, "create_key" => false, "expiration_date" => "2040-01-01T00:00:00Z")
        expect(code).to eq "200"
        expect(body).to eq("expiration_date" => "2040-01-01T00:00:00Z")
        expect(request(:get, path)[1]["public_key"]).to eq public_key
      end

      it "renames the key with 201 and a Location header" do
        code, body, response = request(:put, path, "name" => "k2")
        expect(code).to eq "201"
        expect(body).to eq("name" => "k2")
        expect(response["Location"]).to eq "#{@server.url}#{keys}/k2"

        expect(request(:get, path)[0]).to eq "404"
        expect(request(:get, "#{keys}/k2")[1]).to eq("name" => "k2", "public_key" => public_key, "expiration_date" => "infinity")
        expect(request(:get, keys)[1].map { |k| k["name"] }).to eq %w{default k2}
      end

      it "answers 409 when renaming onto an existing key" do
        request(:post, keys, "name" => "k2", "create_key" => true, "expiration_date" => "infinity")
        expect(request(:put, path, "name" => "k2")[0]).to eq "409"
        expect(request(:put, path, "name" => "default")[0]).to eq "409"
        expect(request(:get, path)[1]["public_key"]).to eq public_key
      end

      it "answers 404 for a key that does not exist" do
        expect(request(:put, "#{keys}/nope", "expiration_date" => "infinity")[0]).to eq "404"
      end
    end
  end
end
