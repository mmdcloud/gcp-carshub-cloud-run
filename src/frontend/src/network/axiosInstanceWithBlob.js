import axios from 'axios';
import { attachRuntimeBaseUrl } from '@/config/runtimeConfig';

const axiosInstanceWithBlob = attachRuntimeBaseUrl(
	axios.create({
		// Configuration
		timeout: 10000,
		headers:{
			Accept:"multipart/form-data"
		}
	})
);

export default axiosInstanceWithBlob;