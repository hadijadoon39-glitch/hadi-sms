-- HADI SMS — Storage bucket limits (run once in Supabase SQL Editor)
-- Purpose: stop any single big file from eating the Free plan's 1 GB storage.
-- App already compresses photos to WebP (~50-150 KB), so 2 MB is a safe cap.

update storage.buckets
set file_size_limit = 2097152, -- 2 MB
    allowed_mime_types = array['image/webp', 'image/jpeg', 'image/png']
where id in ('school-assets', 'teacher-avatars');

-- Check the result:
select id, file_size_limit, allowed_mime_types from storage.buckets;
