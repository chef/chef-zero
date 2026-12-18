require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "openssl"
require "uri" unless defined?(URI)

describe ChefZero::Endpoints::ActorDefaultKeyEndpoint do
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
    [response.code, response.body.to_s.empty? ? nil : JSON.parse(response.body)]
  end

  %w{clients users}.each do |actors|
    context "PUT /#{actors}/NAME/keys/default" do
      let(:name) { "#{actors}-#{rand(1 << 32).to_s(16)}" }
      let(:root) { self.class.actor_root(actors) }
      let(:path) { "#{root}/#{name}/keys/default" }

      before :each do
        body = { "name" => name, "create_key" => true }
        body.merge!("username" => name, "display_name" => name, "email" => "#{name}@example.com", "password" => "secret") if actors == "users"
        code, = request(:post, root, body)
        expect(code).to eq "201"
        _, @original = request(:get, path)
      end

      it "generates a new key pair when create_key is true" do
        code, body = request(:put, path, "name" => "default", "create_key" => true)
        expect(code).to eq "200"
        expect(body).not_to have_key("create_key")
        expect(body["private_key"]).to start_with("-----BEGIN RSA PRIVATE KEY-----")
        expect(body["public_key"]).not_to eq @original["public_key"]

        # The stored key is the public half of the returned private key.
        stored = request(:get, path)[1]["public_key"]
        expect(stored).to eq body["public_key"]
        expect(OpenSSL::PKey::RSA.new(body["private_key"]).public_key.to_pem).to eq stored
      end

      it "stores a public key it is given" do
        public_key = OpenSSL::PKey::RSA.new(2048).public_key.to_pem
        code, body = request(:put, path, "name" => "default", "public_key" => public_key)
        expect(code).to eq "200"
        expect(body["public_key"]).to eq public_key
        expect(body).not_to have_key("private_key")
        expect(request(:get, path)[1]["public_key"]).to eq public_key
      end

      it "keeps the existing key when the body names no new one" do
        code, = request(:put, path, "name" => "default", "create_key" => false)
        expect(code).to eq "200"
        expect(request(:get, path)[1]["public_key"]).to eq @original["public_key"]
      end

      it "answers 404 and creates nothing when the actor has no default key" do
        code, = request(:delete, path)
        expect(code).to eq "200"
        code, body = request(:put, path, "name" => "default", "create_key" => true)
        expect(code).to eq "404"
        expect(body["error"]).to eq ["There is no key named default associated with #{name}."]
        expect(request(:get, path)[0]).to eq "404"
      end
    end
  end
end
