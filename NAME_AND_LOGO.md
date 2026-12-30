# The name, the icon and the logo

The MIT license of this repository covers the code, the tests, the tools and the documentation. It does **not** cover:

- the name "Black Bambu";
- the icon of the app (`App/Resources/Assets.xcassets/AppIcon.appiconset`);
- the logo and the leaf of the menu bar (the `leaf-…` images in `App/Resources/Assets.xcassets/Icons`), and any image made from them.

They say who made the app. They stay the property of SYGEN SAS, all rights reserved.

**You can**, without asking: build the app as it is for yourself, fork this repository to propose a change, show screenshots of it, write about it, and say that your project comes from Black Bambu.

**You cannot**, without a written agreement: give or sell a version of the app under this name, with this icon or this logo, or let people think that yours is this one.

To share your own version, which the license allows, change:
1. the name: `PRODUCT_NAME` and `CFBundleDisplayName` in `project.yml`, and "Black Bambu" in the texts (`App/Resources/*.xcstrings`);
2. the icon and the leaf, in `App/Resources/Assets.xcassets`;
3. the identifier, and your own address and key for the updates, in `Config/Local.xcconfig`.
