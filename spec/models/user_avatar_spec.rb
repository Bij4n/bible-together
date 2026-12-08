require "rails_helper"
require "vips"

# Avatars are the app's only image processing: an Active Storage variant,
# made by image_processing on libvips. Nothing else exercised it, so a gem
# or libvips upgrade could break every uploaded avatar without a red test.
RSpec.describe User, "avatar" do
  it "processes the square variant the avatar helper shows" do
    user = create(:user)
    png = Vips::Image.black(400, 300).write_to_buffer(".png")
    user.avatar.attach(io: StringIO.new(png), filename: "avatar.png", content_type: "image/png")

    variant = user.avatar.variant(resize_to_fill: [ 256, 256 ]).processed

    image = Vips::Image.new_from_buffer(variant.download, "")
    expect([ image.width, image.height ]).to eq([ 256, 256 ])
  end
end
