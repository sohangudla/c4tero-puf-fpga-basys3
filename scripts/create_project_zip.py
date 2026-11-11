import os
import zipfile
import sys

def make_project_zip(src_dir, output_zip_path):
    exclude_dirs = {'.xil', '__pycache__', '.srcs'}
    exclude_extensions = {'.log', '.jou', '.str', '.backup.log', '.backup.jou'}
    exclude_files = {'usage_statistics_webtalk.html', 'usage_statistics_webtalk.xml'}

    print(f"Creating ZIP archive at: {output_zip_path}")
    total_files = 0
    total_bytes = 0

    with zipfile.ZipFile(output_zip_path, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as zipf:
        for root, dirs, files in os.walk(src_dir):
            # Exclude unwanted directories
            dirs[:] = [d for d in dirs if d.lower() not in exclude_dirs and not d.startswith('.')]

            for f in files:
                f_lower = f.lower()
                # Skip the zip file itself if created in the same folder
                if f_lower.endswith('.zip'):
                    continue
                # Skip temporary logs and junk files
                if any(f_lower.endswith(ext) for ext in exclude_extensions):
                    continue
                if f_lower in exclude_files:
                    continue
                if f_lower.startswith('vivado_') and (f_lower.endswith('.log') or f_lower.endswith('.jou')):
                    continue

                full_path = os.path.join(root, f)
                rel_path = os.path.relpath(full_path, src_dir)
                archive_name = os.path.join('c4tero_puf_project', rel_path)

                file_size = os.path.getsize(full_path)
                zipf.write(full_path, archive_name)
                total_files += 1
                total_bytes += file_size

    zip_size_mb = os.path.getsize(output_zip_path) / (1024 * 1024)
    print(f"Successfully packaged {total_files} files ({total_bytes / (1024*1024):.2f} MB uncompressed)")
    print(f"Final ZIP size: {zip_size_mb:.2f} MB")

if __name__ == '__main__':
    src = os.path.abspath(r'c:\Users\admin\Downloads\ALL PROJECTS REPORTS\hst proj\anthst')
    out_zip = os.path.join(src, 'c4tero_puf_project.zip')
    make_project_zip(src, out_zip)
    
    # Also copy to parent directory for easy access
    parent_zip = os.path.abspath(r'c:\Users\admin\Downloads\ALL PROJECTS REPORTS\hst proj\c4tero_puf_project.zip')
    import shutil
    shutil.copyfile(out_zip, parent_zip)
    print(f"Copied to parent directory: {parent_zip}")
