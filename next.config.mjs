/** @type {import('next').NextConfig} */
const nextConfig = {
  // Self-contained server in .next/standalone, used by the Dockerfile.
  output: "standalone",
};

export default nextConfig;
