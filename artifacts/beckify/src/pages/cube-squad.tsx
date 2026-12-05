import { CubeSquad } from "@/components/games/CubeSquad";
import { SchemaHead, videoGameSchema } from "@/components/seo/SchemaHead";
import { PAGE_SEO } from "@/data/seo-copy.mjs";

export default function CubeSquadPage() {
  return (
    <>
      <SchemaHead
        title={PAGE_SEO["/games/cube-squad"].title}
        description={PAGE_SEO["/games/cube-squad"].description}
        path="/games/cube-squad"
        schema={videoGameSchema(
          "Cube Squad",
          PAGE_SEO["/games/cube-squad"].description,
          "/games/cube-squad",
        )}
      />
      <CubeSquad />
    </>
  );
}
