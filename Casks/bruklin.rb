cask "bruklin" do
  version "1.0.0"
  sha256 "REPLACE_WITH_SHA256_OF_bruklin.zip"

  url "https://github.com/robertleib/bruklin/releases/download/v#{version}/bruklin.zip"
  name "brüklin"
  desc "Menu bar app that keeps your Mac awake with the lid closed"
  homepage "https://github.com/robertleib/bruklin"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :big_sur"

  app "brüklin.app"

  uninstall quit:   "com.robertleib.bruklin",
            script: {
              executable: "/usr/bin/pmset",
              args:       ["-a", "disablesleep", "0"],
              sudo:       true,
            },
            delete: "/etc/sudoers.d/bruklin"

  zap trash: "~/Library/Preferences/com.robertleib.bruklin.plist"
end
